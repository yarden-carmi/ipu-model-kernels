{% if in0_d2 <= 512 %}
{% set chunks = in0_d2 // 128 %}
{# Keep all K chunks of one output channel in cyclic slots. Stream
   input chunks through R0 and reduce directly into the output lane. #}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro store_fast(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; BNE LR13 CR0 tile_fast ;;
{% endmacro %}
{% macro token(last=false) %}
{% for c in range(chunks) %}
    {{ dot(['LR0', 'LR6', 'LR15', 'LR1'][c], 'R0') }}{% if c == 0 %} ; INC LR2 1 ; DEC LR13 1{% endif %}{% if c + 1 < chunks or not last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %}{% if c + 1 == chunks and not last %} ; BNE LR2 LR8 position_fast{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro dot(slot, reg) %}
MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR2 {{ f }}
{%- endmacro %}
{% macro cache() %}
    SUB LR4 LR10 CR1 ;;
{% for slot in ['LR0', 'LR6', 'LR15', 'LR1'][:chunks] %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ; SET LR6 CR0 ;;
    DEC LR7 1 ; INC LR6 128 ;;
    ADD LR15 LR6 LR6 ;;
    ADD LR1 LR15 LR6 ;;
batch_fast:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
feature_fast:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
    DEC LR12 1 ;;
tile_fast:
    {{ cache() }}
    SET LR2 CR0 ; SET LR3 LR12 ;;
{% if bias %}
    LD.MULT R0 LR14 {{ cr.b }} ; ADD LR8 LR14 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% endif %}
    DEC LR2 1 ; SET LR8 CR0 ;;
    INC LR8 127 ;;
    BLT.S LR8 LR13 full_count ;;
    SET LR8 LR13 ;;
    DEC LR8 2 ; BEQ LR13 CR1 final_fast ;;
    B position_fast ;;
full_count:
    DEC LR8 1 ;;
position_fast:
    {{ token() }}
final_fast:
    {{ token(true) }}
    SET LR12 LR3 ; BEQ LR13 CR0 tail_fast ;;
    {{ store_fast(cr.full) }}
tail_fast:
    {{ store_fast(cr.tail) }}
    INC LR10 {{ chunks }} ; DEC LR11 1 ;;
    BNE LR11 CR0 advance_feature ;;
    ADD LR5 LR12 {{ cr.batch_step }} ; DEC LR9 1 ;;
    INC LR5 1 ;;
    BNE LR9 CR0 batch_fast ;;
    HALT ;;
advance_feature:
    INC LR14 2 ; B feature_fast ;;
{% else %}
{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_input(ra) %}
    LD.MULT {{ ra }} LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1
{%- endmacro %}
{% macro load_weight(slot) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
tile:
{% if bias %}
    SET LR6 LR14 ; SET LR2 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ;;
{% for p in range(2) %}
    MULT.VE {{ 'LR0' if p % 2 else 'LR1' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p == 0 %}.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ;;
{% endif %}
position:
    SUB LR3 LR12 CR1 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    {{ load_input('R0') }} ;;
{% for i in range(2) %}
chunk{{ i }}:
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R' ~ i) }} ; {{ load_weight('LR1') }} ; BEQ LR8 CR0 last_chunk{{ i }} ;;
    {{ product('LR1', 'R' ~ i) }} ; {{ load_input('R' ~ (1-i)) }}{% if i %} ; B chunk0{% endif %} ;;
{% endfor %}
{% for i in range(2) %}
last_chunk{{ i }}:
    {{ product('LR1', 'R' ~ i) }}{% if not i %} ; B finish_position{% endif %} ;;
{% endfor %}
finish_position:
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR13 1 ; INC LR2 1 ;;
    BEQ LR13 CR0 last_tile ;;
    BLT.S LR2 LR1 position ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ;;
    BNE LR11 CR0 feature ;;
    ADD LR5 LR12 {{ cr.batch_step }} ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
{% endif %}
