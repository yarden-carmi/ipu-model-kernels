{# Broadcast each feature scalar into a tile of output channels.  The
   view walks the flattened storage by M, rather than by one. #}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% set single_chunk_walk = in0_d2 <= 128 or in0_d2 % 128 == 0 %}
{% set three_chunks = 256 < in0_d2 < 384 %}
{% set lane_block = in0_d2 if in0_d2 % 128 else 128 %}
{% set step = in0_d1 % in0_d2 %}
{# With gcd(step, 320) = 4, an 80-state walk covers all chunk and
   wrap decisions. The two low lane bits are invariant. #}
{% set periodic = in0_d2 == 320 and step % 4 == 0 and step % 8 != 0 and step % 5 != 0 %}
{% macro walk_state(i) %}
{% set lane = (i * step) % 320 %}
{% set chunk = lane // 128 %}
{% set wrap = lane + step >= 320 %}
walk_{{ lane }}:
    ADD LR3 LR2 {{ ['CR0', 'CR1', 'LR13'][chunk] }} ; SUB LR11 LR5 {{ ['CR0', 'LR14', 'LR15'][chunk] }} ; DEC LR6 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BEQ LR6 CR1 last_feature_three ;;
    {{ mac('LR11') }} ; {{ weight() }} ; ADD LR2 LR2 {{ 'LR12' if wrap else cr.step_rows }} ; {{ 'DEC' if wrap else 'INC' }} LR5 {{ 320 - step if wrap else step }}{% if i == 79 %} ; B walk_0{% endif %} ;;
{% endmacro %}
{% macro load_chunk(chunk) %}
    LD.MULT R0 LR3 {{ cr.in0 }}{% if chunk %} ; ADD LR3 LR2 {{ 'CR1' if chunk == 1 else 'LR13' }} ; SUB LR11 LR5 {{ 'LR14' if chunk == 1 else 'LR15' }}{% else %} ; SET LR3 LR2 ; SET LR11 LR5{% endif %} ; DEC LR6 1 ; BEQ LR6 CR1 last_feature_three ;;
    {{ mac('LR11') }} ; {{ weight() }} ; ADD LR2 LR2 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lane }} ; BLT.S LR5 LR12 feature_three ;;
    SUB LR5 LR5 {{ cr.block }} ; ADD LR2 LR2 {{ cr.block_rows }} ; B feature_three ;;
{% endmacro %}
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
{% if three_chunks %}
    ADD LR15 LR14 LR14 ; SET LR12 {{ cr.step_rows if periodic else cr.block }} ; ADD LR13 LR0 CR1 ;;
{% if periodic %}
    ADD LR12 LR12 {{ cr.block_rows }} ; INC LR13 1 ;;
{% else %}
    SUB LR12 LR12 {{ cr.step_lane }} ;;
    INC LR13 1 ;;
{% endif %}
{% endif %}
{% endif %}
row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR5 LR10 ; SET LR6 {{ cr.k }} ;;
    {{ weight() }}{% if periodic %} ; SET LR11 CR0{% endif %} ;;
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
{% elif periodic %}
    {{ mac('CR1', first=true) }} ; {{ weight() }} ; INC LR11 4 ;;
{% for group in range(5) %}
{% for j in range(16) %}
{% set lane = (group * 16 + j) * 4 %}
{% if lane < 316 %}
    BLT.S LR5 LR11 walk_{{ lane }} ; INC LR11 4 ;;
{% endif %}
{% endfor %}
{% endfor %}
    B walk_316 ;;
{% for group in range(5) %}
{% for j in range(16) %}
    {{ walk_state(group * 16 + j) }}
{% endfor %}
{% endfor %}
last_feature_three:
    {{ mac('LR11') }} ;;
{% elif three_chunks %}
    {# Select one physical chunk directly and prefetch weights in the MAC. #}
    {{ mac('CR1', first=true) }} ; {{ weight() }} ;;
feature_three:
    BGE.S LR5 LR15 chunk_two ;;
    BLT.S LR5 LR14 chunk_zero ;;
     {{ load_chunk(1) }}
chunk_zero:
     {{ load_chunk(0) }}
chunk_two:
     {{ load_chunk(2) }}
last_feature_three:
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
