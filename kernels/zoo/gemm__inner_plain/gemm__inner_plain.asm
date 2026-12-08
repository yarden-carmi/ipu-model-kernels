{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_input(ra, decrement=true) %}
    LD.MULT {{ ra }} LR3 {{ cr.in0 }} ; INC LR3 1{% if decrement %} ; DEC LR8 1{% endif %}
{%- endmacro %}
{% macro load_weight(slot) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{# Keep both precision planes of two K chunks resident across a full output tile. #}
{% macro pair_position(prefetch) %}
    {{ product('LR0', 'R0') }} ; LD.MULT R1 LR3 {{ cr.in0 }} ; INC LR3 1 ; INC LR2 1 ;;
    {{ product('LR1', 'R0') }} ;;
    {{ product('LR6', 'R1') }}{% if prefetch %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pair_stride }}{% endif %} ;;
    {{ product('LR8', 'R1') }}{% if prefetch %} ; BLT.S LR2 LR15 {{ prefetch }}{% endif %} ;;
{%- endmacro %}
{% macro pair(label, offset) %}
    SET LR3 LR12 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR3 {{ cr.in0 }}{% if offset %} ; INC LR3 {{ offset }}{% endif %} ;;
{% for slot in ['LR0', 'LR1', 'LR6', 'LR8'] %}
    {{ load_weight(slot) }} ;;
{% endfor %}
{{ label }}:
    {{ pair_position(label) }}
    {{ pair_position(false) }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    SET LR15 LR1 ;;
    DEC LR15 1 ;;
    DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
tile:
{% if bias %}
    SET LR6 LR14 ; SET LR2 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ;;
{% endif %}
    SET LR8 LR1 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    BNE LR8 {{ cr.out0_d1 }} position ;;
    SET LR8 {{ cr.chunks }} ; SET LR4 LR10 ;;
    DEC LR8 2 ;;
    BEQ LR8 CR0 cached_tile ;;
    DEC LR8 2 ;;
    BNE LR8 CR0 position ;;
cached_tile:
    ADD LR6 LR1 LR1 ; DEC LR15 1 ;;
    ADD LR8 LR6 LR1 ;;
    {{ pair('first_pair', 0) }}
    SET LR2 {{ cr.chunks }} ;;
    DEC LR2 2 ;;
    BEQ LR2 CR0 cached_end ;;
    {{ pair('second_pair', 2) }}
cached_end:
    ADD LR12 LR3 CR1 ; DEC LR13 128 ; INC LR15 1 ;;
    BEQ LR13 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
position:
    SET LR3 LR12 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% for i in range(2) %}
chunk{{ i }}:
    {{ load_weight('LR0') }}{% if not i %} ; DEC LR8 1{% endif %} ;;
    {{ product('LR0', 'R' ~ i) }} ; {{ load_weight('LR1') }} ; BEQ LR8 CR0 last_chunk{{ i }} ;;
    {{ product('LR1', 'R' ~ i) }} ; {{ load_input('R' ~ (1-i), not i) }}{% if i %} ; B chunk0{% endif %} ;;
{% endfor %}
{% for i in range(2) %}
last_chunk{{ i }}:
    {{ product('LR1', 'R' ~ i) }} ; ADD LR12 LR12 {{ cr.chunks }} ; DEC LR13 1 ; BEQ LR13 CR1 last_tile ;;
    INC LR2 1 ; BLT.S LR2 LR15 position ;;
    {{ store(cr.full) }}
    B tile ;;
{% endfor %}
last_tile:
    {{ store(cr.tail) }}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ;;
    BNE LR11 CR0 feature ;;
    SET LR5 LR12 ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
