{# Broadcast each feature scalar into a tile of output channels.  The
   view walks the flattened storage by M, rather than by one. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% set single_chunk_walk = in0_d2 <= 128 or in0_d2 % 128 == 0 %}
{% set lane_block = in0_d2 if in0_d2 % 128 else 128 %}
{% macro mac(src, first=false) %}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR9 {{ cr.rows }} ; DEC LR1 1 ;;
{% if single_chunk_walk and in0_d1 % lane_block %}
    SET LR12 {{ cr.block }} ;;
    SUB LR12 LR12 {{ cr.step_lane }} ;;
{% endif %}
{% if in0_d2 > 128 and in0_d2 % 128 %}
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    INC LR14 1 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR5 LR10 ; SET LR6 {{ cr.k }} ;;
    {{ weight() }} ;;
{% if single_chunk_walk %}
    {# Input and weight loads occupy alternating words. Compare the old
       lane against block - step, then correct the address only on carry. #}
    {{ mac('CR1', first=true) }} ; {{ weight() }} ;;
feature:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR11 LR5 ; DEC LR6 1 ; BEQ LR6 CR1 final_feature ;;
{% if in0_d1 % lane_block == 0 %}
    {{ mac('LR11') }} ; {{ weight() }} ; ADD LR2 LR2 {{ cr.step_rows }} ; B feature ;;
{% else %}
    {{ mac('LR11') }} ; {{ weight() }} ; ADD LR2 LR2 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lane }} ; BLT.S LR5 LR12 feature ;;
    SUB LR5 LR5 {{ cr.block }} ; ADD LR2 LR2 {{ cr.block_rows }} ; B feature ;;
{% endif %}
final_feature:
    {{ mac('LR11') }} ;;
{% else %}
    {{ mac('CR1', first=true) }} ;;
feature:
    SET LR3 LR2 ; SET LR11 LR5 ; {{ weight() }} ;;
locate_chunk:
    BLT.S LR11 LR14 load_scalar ;;
    SUB LR11 LR11 LR14 ; INC LR3 1 ; B locate_chunk ;;
load_scalar:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ mac('LR11') }} ; DEC LR6 1 ; ADD LR2 LR2 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lane }} ; BEQ LR6 CR1 tile_done ;;
    BLT.S LR5 {{ cr.block }} feature ;;
    SUB LR5 LR5 {{ cr.block }} ; ADD LR2 LR2 {{ cr.block_rows }} ; B feature ;;
{% endif %}
tile_done:
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; DEC LR9 1 ; BEQ LR9 CR1 done ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.block }} row ;;
    SET LR10 CR0 ; ADD LR8 LR8 {{ cr.block_rows }} ; B row ;;
done:
    HALT ;;
