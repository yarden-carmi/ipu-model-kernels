{% set width = out0_d3 * (2 if out0_d3 <= 64 and out0_d2 % 2 == 0 else 1) %}
{% set fast = in0_d2 == k and width <= 128 and n % width == 0 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
{% set stripes = (width + 127) // 128 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value.bit_length()-1,-1,-1) %}
    ADD {{ reg }} {{ reg }} {{ reg }}{% if (value // 2**i) % 2 %} ; INC {{ reg }} 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro load(slot) %}LD.MULT.CYCLIC LR5 {{ cr.w }} {{ slot }} ; INC LR5 1{% endmacro %}
{% macro mac(slot, idx, acc) %}
    MULT.RC.VE {{ slot }} {{ idx }} 0 LR0 {{ full }} {{ qi }} ; {{ acc }}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
{% if fast %}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; DEC LR5 1 ;;
tile:
{% if bias %}
    {{ load('LR0') }} ; SET LR6 LR2 ; SET LR14 {{ cr.tap_counts }}.L ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; {{ load('LR0') }} ; SUB LR6 LR6 {{ cr.pitch }} ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD') }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.pitch }} ;;
{% else %}
    SET LR6 LR2 ; SET LR14 {{ cr.tap_counts }}.L ; INC LR5 2 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ load('LR0') }} ;;
    {{ mac('LR0', 'LR3', 'ACC.ADD.FIRST') }} ; {{ load('LR0') }} ; DEC LR14 1 ; BEQ LR14 CR1 final_tap ;;
    {{ mac('LR0', 'LR3', 'ACC.ADD') }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.pitch }} ;;
{% endif %}
tap:
    {{ load('LR0') }} ;;
    {{ mac('LR0', 'LR3', 'ACC.ADD') }} ; {{ load('LR0') }} ; DEC LR14 1 ; BEQ LR14 CR1 final_tap ;;
    {{ mac('LR0', 'LR3', 'ACC.ADD') }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.pitch }} ; B tap ;;
final_tap:
    {{ mac('LR0', 'LR3', 'ACC.ADD') }} ; {{ store(tail) }} ; INC LR1 1 ; BNE LR5 {{ cr.weight_last }} tile ;;
    BEQ LR1 {{ cr.out_last }} done ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ; BEQ LR9 {{ cr.seq0 }}.L next_batch ;;
    INC LR9 1 ; INC LR3 1 ;;
    INC.MODP2 LR3 CR0 7 ;;
    BEQ LR3 CR0 next_tile ;;
    B tile ;;
next_tile:
    INC LR2 1 ; B tile ;;
next_batch:
    ADD LR8 LR8 {{ cr.rewind }} ; SET LR9 CR0 ; SET LR3 CR0 ;;
    ADD LR8 LR8 {{ cr.pitch }} ;;
    SET LR2 LR8 ; B tile ;;
{% else %}
{# Scalar fallback: eight coefficients share a row at legal RC window
   starts. AGG with ds(1) selects one product and accumulates in its final lane. #}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
row_group:
    {{ number('LR15', stripes) }}
row:
    SET LR2 CR0 ;;
lane:
    SET LR5 LR4 ; SET LR6 LR10 ; SET LR7 LR11 ;;
    DEC LR5 1 ;;
    SET LR8 LR12 ; SET LR9 LR13 ; SET LR14 {{ cr.tap_counts }}.L ;;
{% if bias %}
    {{ load('LR0') }} ;;
    {{ mac('LR3', 'CR1', 'AGG.SUM.FIRST LR2 ' ~ cr.seq1 ~ '.L') }} ; {{ load('LR0') }} ;;
    {{ mac('LR3', 'CR1', 'AGG.SUM LR2 ' ~ cr.seq1 ~ '.L') }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% else %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR5 2 ;;
    {{ load('LR0') }} ;;
    {{ mac('LR3', 'LR7', 'AGG.SUM.FIRST LR2 ' ~ cr.seq1 ~ '.L') }} ; {{ load('LR0') }} ; DEC LR14 1 ; B scalar_low ;;
{% endif %}
scalar_tap:
    {{ load('LR0') }} ;;
    {{ mac('LR3', 'LR7', 'AGG.SUM LR2 ' ~ cr.seq1 ~ '.L') }} ; {{ load('LR0') }} ; DEC LR14 1 ;;
scalar_low:
    {{ mac('LR3', 'LR7', 'AGG.SUM LR2 ' ~ cr.seq1 ~ '.L') }} ; BEQ LR8 {{ cr.seq0 }}.H wrap_feature ;;
    INC LR8 1 ; ADD LR6 LR6 {{ cr.pitch }} ; B scalar_next ;;
wrap_feature:
    SET LR8 CR0 ; BEQ LR9 {{ cr.seq0 }}.L wrap_batch ;;
    INC LR9 1 ; INC LR7 1 ; SUB LR6 LR6 {{ cr.rewind }} ;;
    INC.MODP2 LR7 CR0 7 ;;
    BNE LR7 CR0 scalar_next ;;
    INC LR6 1 ; B scalar_next ;;
wrap_batch:
    SET LR9 CR0 ; SET LR7 CR0 ; INC LR6 1 ;;
scalar_next:
    BEQ LR14 CR0 channel_next ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; B scalar_tap ;;
channel_next:
    BNE LR5 {{ cr.weight_last }} channel_step ;;
    BNE LR3 {{ cr.seq1 }}.H channel_step ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 LR6 ;;
    SET LR11 LR7 ; SET LR12 LR8 ; SET LR13 LR9 ; B channel_done ;;
channel_step:
    INC LR3 16 ;;
    INC.MODP2 LR3 CR0 7 ;;
    BNE LR3 CR0 channel_done ;;
    ADD LR4 LR4 {{ cr.block_rows }} ;;
channel_done:
    INC LR2 1 ;;
{% if stripes > 1 %}
    BEQ LR15 CR1 tail_lane ;;
    SET LR14 CR0 ; INC LR14 128 ;;
    BLT.S LR2 LR14 lane ;;
    {{ store(full) }} ; INC LR1 1 ; DEC LR15 1 ; B row ;;
tail_lane:
{% endif %}
    BLT.S LR2 {{ cr.tap_counts }}.H lane ;;
    {{ store(tail) }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.out_last }} row_group ;;
{% endif %}
done:
    HALT ;;
