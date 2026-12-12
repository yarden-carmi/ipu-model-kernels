{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack_rows = (in0_d0 + 1) // 2 %}
{% macro bump(r, n) %}
    {% for bit in range(n.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
    {% if (n // (2**bit)) % 2 %}INC {{ r }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro imm(r, n) %}
    SET {{ r }} CR0 ;; {{ bump(r, n) }}
{% endmacro %}
{% macro mac(scalar, op='ACC.ADD') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro load_input() %}
    {# Flat view address = LR5 * in0_d2 + LR6. Split LR5 into
       stored axes 0 and 1, then map the latter into its 64-item group. #}
    SET LR13 LR5 ; SET LR14 CR0 ;;
    {% set plane = ((in0_d1 + 63) // 64) * pack_rows %}
    SET LR0 CR0 ;;
    {% for bit in range(plane.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD LR0 LR0 LR0 ;;{% endif %}
    {% if (plane // (2**bit)) % 2 %}ADD LR0 LR0 LR6 ;;{% endif %}
    {% endfor %}
axis0_{{caller_id}}:
    BLT.S LR13 LR8 axis1_{{caller_id}} ;;
    SUB LR13 LR13 LR8 ; INC LR14 1 ; B axis0_{{caller_id}} ;;
axis1_{{caller_id}}:
    {% set groups = (in0_d1 + 63) // 64 %}
    {% if 1 < groups <= 8 %}
    {% for group in range(groups - 1) %}
    DEC LR13 64 ;;
    BLT.S LR13 CR0 restore_{{caller_id}} ;;
    INC LR0 {{ pack_rows }} {% if loop.last %}; B slot_{{caller_id}}{% endif %} ;;
    {% endfor %}
restore_{{caller_id}}:
    INC LR13 64 ;;
slot_{{caller_id}}:
    SET LR13 LR13 ;;
    {% elif groups > 8 %}
    DEC LR13 64 ;;
    BLT.S LR13 CR0 restore_{{caller_id}} ;;
    INC LR0 {{ pack_rows }} ; B axis1_{{caller_id}} ;;
restore_{{caller_id}}:
    INC LR13 64 ;;
    {% else %}
    SET LR13 LR13 ;;
    {% endif %}
    {# Convert the slot's word offset to a physical row and lane. #}
    {% if in0_d0 <= 128 and 128 % in0_d0 == 0 %}
    {% set slots = 128 // in0_d0 %}
    {% if slots < 64 and in0_d1 > slots %}
    {% if slots * 2 >= 64 %}
    BLT.S LR13 LR11 lane_{{caller_id}} ;;
    DEC LR13 {{ slots }} ; INC LR0 1 ;;
    {% else %}
slot_row_{{caller_id}}:
    BLT.S LR13 LR11 lane_{{caller_id}} ;;
    DEC LR13 {{ slots }} ; INC LR0 1 ; B slot_row_{{caller_id}} ;;
    {% endif %}
lane_{{caller_id}}:
    {% endif %}
    {% for bit in range(in0_d0.bit_length() - 1) %}ADD LR13 LR13 LR13 ;;{% endfor %}
    ADD LR14 LR14 LR13 ;;
    {% else %}
    SET LR11 LR13 ; SET LR13 CR0 ;;
    {% for bit in range(in0_d0.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD LR13 LR13 LR13 ;;{% endif %}
    {% if (in0_d0 // (2**bit)) % 2 %}ADD LR13 LR13 LR11 ;;{% endif %}
    {% endfor %}
    ADD LR14 LR14 LR13 ;;
lane_row_{{caller_id}}:
    BLT.S LR14 {{ cr.full }}.H load_{{caller_id}} ;;
    DEC LR14 128 ; INC LR0 1 ; B lane_row_{{caller_id}} ;;
load_{{caller_id}}:
    {% endif %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR0 CR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    {{ imm('LR8', in0_d1) }}
    SET LR7 CR0 ;;
    {{ imm('LR12', 128) }}
    {% if in0_d0 <= 128 and 128 % in0_d0 == 0 %}
    {{ imm('LR11', 128 // in0_d0) }}
    {% endif %}
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
pixel:
    SET LR4 CR0 ;;
    {{ imm('LR10', (n + 127) // 128) }}
    DEC LR4 1 ;;
tile:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR1 LR9 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {% set caller_id = 'tap' %}
tap:
    {{ load_input() }}
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    ADD LR5 LR5 LR15 ;;
{% if m % in0_d2 %}
    ADD LR6 LR6 {{ cr.pitch }}.H ;;
    BLT.S LR6 {{ cr.pitch }}.L no_carry ;;
    SUB LR6 LR6 {{ cr.pitch }}.L ; INC LR5 1 ;;
no_carry:
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B tap ;;
finish_tile:
    INC LR12 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.sums }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.sums }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ; INC LR12 1 ; DEC LR10 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.wide }}.L {{ cr.sums }} LR12 ; BLT.S CR1 LR10 tile ;;
    INC LR7 1 ; INC LR3 1 ;;
    BEQ LR7 {{ cr.pixels }} transpose ;;
    BLT.S LR3 {{ cr.pitch }}.L pixel ;;
    SET LR3 CR0 ; INC LR2 1 ; B pixel ;;

{# Read each source in pixel-major order and put one channel on each output row. #}
{% set xchunks = (out0_d3 + 127) // 128 %}
{% macro gather(id, base, q, width, dest_ds, fn) %}
    SET LR5 LR6 ; SET LR7 CR0 ;;
gather_{{ id }}:
    LD.MULT R0 LR5 {{ base }} ;;
{% if fn == 'generic' %}
    MULT.EE LR3 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR7 {{ cr.tail }}.H ; INC LR5 1 ; LD.MULT R0 LR5 {{ base }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ ds }} {{ cr.wide }}.L ; AGG.SUM LR7 {{ cr.tail }}.H ; DEC LR5 1 ;;
    ADD LR5 LR5 LR12 ;;
{% else %}
    MULT.EE LR3 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR7 {{ cr.tail }}.H ; ADD LR5 LR5 LR12 ;;
{% endif %}
    INC LR7 1 ;;
    BLT.S LR7 {{ width }} gather_{{ id }} ;;
    SET LR6 LR5 ;;
{% if fn == 'generic' %}
    SET LR7 CR0 ;; INC LR7 128 ;; ACTIVATE.QUANTIZE identity {{ dest_ds }} {{ oq }} {{ cr.sums }} LR7 ;;
    {{ imm('LR5', ((n + 127) // 128) * (3 * k + 3)) }}
    SET LR7 CR0 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; ACTIVATE.QUANTIZE generic {{ dest_ds }} {{ oq }} {{ cr.sums }} LR7 ;;
     SET LR5 CR0 ;; INC LR5 126 ;;
sample_{{ id }}:
     MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE generic {{ dest_ds }} {{ oq }} {{ cr.sums }} LR7 ; BLT.S LR7 LR5 sample_{{ id }} ;;
     {{ imm('LR5', ((n + 127) // 128) * (3 * k + 3) + 3) }}
     LD.MULT R0 LR5 {{ cr.w }} ; SET LR7 CR0 ;;
     SET LR5 CR0 ;; INC LR5 126 ;;
    LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ;;
     MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ;;
sum_{{ id }}:
     MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ; BLT.S LR7 LR5 sum_{{ id }} ;;
     MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ dest_ds }} {{ oq }} {{ cr.sums }} LR0 ;;
     SET LR7 CR0 ;; INC LR7 128 ;; LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ;;
     {{ imm('LR5', ((n + 127) // 128) * (3 * k + 3) + 4) }}
     LD.MULT R0 LR5 {{ cr.w }} ;;
     MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
     MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; ACTIVATE.QUANTIZE relu6 {{ dest_ds }} {{ oq }} {{ cr.sums }} LR7 ;;
     LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ;;
     MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
     MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; ACTIVATE.QUANTIZE relu {{ dest_ds }} {{ oq }} {{ cr.sums }} LR7 ;;
     LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ;;
     MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ dest_ds }} {{ oq }} {{ cr.sums }} LR7 ; LD.MULT R0 LR0 {{ cr.sums }} ;;
     LD.MULT.CYCLIC LR7 {{ cr.sums }} LR0 ;;
     MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ dest_ds }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR11 1 ;;
    INC LR10 1 ;;
{% endmacro %}
{% macro transpose(id, base, q, channels, fn) %}
    {% set stride = ((channels + 127) // 128) * (2 if id == 'gemm' else 1) %}
    {{ imm('LR10', (in1_d1 if id == 'gemm' else 0) * xchunks) }}
    {{ imm('LR12', stride) }}
    {{ imm('LR13', out0_d3 // 128) }}
    {{ imm('LR14', channels) }}
    {{ imm('LR15', out0_d0 * out0_d2) }}
    {{ imm('LR8', out0_d3 % 128) }}
    SET LR2 CR0 ; SET LR9 CR0 ;;
  {% if id == 'gemm' %}INC LR2 129 ;;{% endif %}
y_{{ id }}:
    SET LR4 LR2 ; SET LR1 CR0 ; SET LR3 CR0 ;;
channel_{{ id }}:
    SET LR6 LR4 ; SET LR11 CR0 ;;
{% if out0_d3 >= 128 %}
x_{{ id }}:
    {{ gather(id ~ '_full', base, q, cr.full ~ '.H', ds, fn) }}
    BLT.S LR11 LR13 x_{{ id }} ;;
{% endif %}
{% if out0_d3 % 128 %}
    {{ gather(id ~ '_tail', base, q, 'LR8', cr.tail ~ '.L', fn) }}
{% endif %}
    INC LR1 1 ; INC LR3 1 ;;
    BEQ LR1 LR14 end_y_{{ id }} ;;
    BLT.S LR3 {{ cr.full }}.H channel_{{ id }} ;;
    SET LR3 CR0 ; INC LR4 {{ 2 if id == 'gemm' else 1 }} ; B channel_{{ id }} ;;
end_y_{{ id }}:
    INC LR9 1 ;;
    BEQ LR9 LR15 end_{{ id }} ;;
    {{ imm('LR5', (out0_d1 - channels) * xchunks) }}
    ADD LR10 LR10 LR5 ;;
    {{ imm('LR5', out0_d3 * stride) }}
    ADD LR2 LR2 LR5 ; B y_{{ id }} ;;
end_{{ id }}:
{% endmacro %}
transpose:
    SET LR2 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    {{ imm('LR14', in1_d1) }}
    {{ imm('LR15', in1_d0 * in1_d2) }}
copy_y:
    SET LR4 LR2 ; SET LR1 CR0 ;;
    INC LR1 1 ;;
copy_channel:
    SET LR6 LR4 ;;
{% for chunk in range((in1_d3 + 127) // 128) %}
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail ~ '.L' if loop.last else ds }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% endfor %}
    {{ imm('LR5', in1_d2 * ((in1_d3 + 127) // 128)) }}
    ADD LR4 LR4 LR5 ; INC LR1 1 ; BLT.S LR1 LR14 copy_channel ;;
    {{ imm('LR5', (out0_d1 - in1_d1) * xchunks) }}
    ADD LR10 LR10 LR5 ; INC LR9 1 ;;
    {{ imm('LR5', (in1_d3 + 127) // 128) }}
    ADD LR2 LR2 LR5 ; BLT.S LR9 LR15 copy_y ;;
    {{ transpose('gemm', cr.sums, oq, n, 'generic') }}
    HALT ;;
