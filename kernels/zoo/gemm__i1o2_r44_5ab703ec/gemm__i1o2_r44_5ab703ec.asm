{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_weight(slot) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
batch:
    SET LR11 {{ cr.out0_d3 }} ; SET LR6 LR5 ;;
width:
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR15 {{ cr.out0_d1 }} ;;
feature:
    SET LR12 LR6 ; SET LR13 {{ cr.out0_d2 }} ;;
tile:
{% if bias %}
    SET LR4 LR14 ; LD.MULT R1 LR14 {{ cr.b }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR2 CR0 ;;
position:
    SET LR3 LR12 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    DEC LR3 1 ; DEC LR4 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1 ;;
{% set c = (in0_d1 + 127) // 128 %}
{% if c <= 16 %}
    {{ load_weight('LR0') }} ;;
{% for j in range(2 * c) %}
    {{ product('LR0', 'R0') }}{% if j + 1 < 2 * c %} ; {{ load_weight('LR0') }}{% endif %} ;;
{% if j % 2 == 1 and j + 1 < 2 * c %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% endif %}
{% endfor %}
{% else %}
{% for i in range(2) %}
chunk{{ i }}:
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R' ~ i) }} ; {{ load_weight('LR1') }} ; BEQ LR8 CR0 last_chunk{{ i }} ;;
    {{ product('LR1', 'R' ~ i) }} ; LD.MULT R{{ 1-i }} LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1{% if i %} ; B chunk0{% endif %} ;;
{% endfor %}
{% for i in range(2) %}
last_chunk{{ i }}:
    {{ product('LR1', 'R' ~ i) }}{% if not i %} ; B finish_position{% endif %} ;;
{% endfor %}
{% endif %}
finish_position:
    ADD LR12 LR12 {{ cr.hstep }} ; DEC LR13 1 ; INC LR2 1 ;;
    BEQ LR13 CR0 last_tile ;;
    BLT.S LR2 LR1 position ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    ADD LR10 LR10 {{ cr.chunks }} ; INC LR14 2 ; DEC LR15 1 ;;
    ADD LR10 LR10 {{ cr.chunks }} ;;
    BNE LR15 CR0 feature ;;
    ADD LR6 LR6 {{ cr.chunks }} ; DEC LR11 1 ;;
    BNE LR11 CR0 width ;;
    ADD LR5 LR5 {{ cr.batchstep }} ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
