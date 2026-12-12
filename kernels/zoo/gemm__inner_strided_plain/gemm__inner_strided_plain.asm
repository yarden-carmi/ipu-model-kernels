{# Broadcast each feature scalar into a tile of output channels.  The
   view walks the flattened storage by M, rather than by one. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{%- endmacro %}
{# For a half-row view step, two features return to the starting lane.
   Compute both row strides once and alternate activation and weight loads. #}
{% set paired = in0_d2 % 128 == 0 and in0_d1 % 128 == 64 and k >= 4 and k % 2 == 0 %}
{% macro pair(last=false) %}
    {{ weight() }} ;;
    {{ mac('LR10') }} ; ADD LR2 LR2 LR15 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ weight() }} ;;
    {{ mac('LR11') }}{% if not last %} ; ADD LR2 LR2 LR13 ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR6 2 ; BLT.S CR1 LR6 feature_pair{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR9 {{ cr.rows }} ; DEC LR1 1 ;;
{% if paired %}
    SET LR12 {{ cr.step_rows }} ; SET LR14 {{ cr.step_lane }} ;;
    INC LR12 1 ;;
{% endif %}
{% if in0_d2 > 128 and in0_d2 % 128 %}
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    INC LR14 1 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;;
{% if paired %}
    DEC LR4 1 ; ADD LR11 LR10 LR14 ; BLT.S LR10 LR14 low_half ;;
    SUB LR11 LR10 LR14 ; SET LR15 LR12 ; SET LR13 {{ cr.step_rows }} ; B tile ;;
low_half:
    SET LR15 {{ cr.step_rows }} ; SET LR13 LR12 ;;
{% else %}
    DEC LR4 1 ;;
{% endif %}
tile:
{% if paired %}
    SET LR2 LR8 ; SET LR6 {{ cr.k }} ;;
    {{ weight() }} ; DEC LR6 3 ;;
    {{ mac('CR1', first=true) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
feature_pair:
    {{ pair() }}
    {{ pair(last=true) }}
{% else %}
    SET LR2 LR8 ; SET LR5 LR10 ; SET LR6 {{ cr.k }} ;;
    {{ weight() }} ;;
    {{ mac('CR1', first=true) }} ;;
feature:
    SET LR3 LR2 ; SET LR11 LR5 ; {{ weight() }} ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
locate_chunk:
    BLT.S LR11 LR14 load_scalar ;;
    SUB LR11 LR11 LR14 ; INC LR3 1 ; B locate_chunk ;;
load_scalar:
{% endif %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ mac('LR11') }} ; DEC LR6 1 ; BEQ LR6 CR1 tile_done ;;
    ADD LR2 LR2 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lane }} ;;
    BLT.S LR5 {{ cr.block }} feature ;;
    SUB LR5 LR5 {{ cr.block }} ; ADD LR2 LR2 {{ cr.block_rows }} ; B feature ;;
tile_done:
{% endif %}
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; DEC LR9 1 ; BEQ LR9 CR1 done ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.block }} row ;;
    SET LR10 CR0 ; ADD LR8 LR8 {{ cr.block_rows }} ; B row ;;
done:
    HALT ;;
