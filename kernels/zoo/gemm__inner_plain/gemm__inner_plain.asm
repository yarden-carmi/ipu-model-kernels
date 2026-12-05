{% set c = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR8', 'LR15'] %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 128 ; DEC LR6 1 ; SET LR5 CR0 ;;
    ADD LR8 LR1 LR1 ; SET LR7 LR6 ; SET LR9 {{ cr.out0_d0 }} ;;
    ADD LR15 LR8 LR1 ;;
batch:
    SET LR4 LR6 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 LR6 ;;
feature:
    {% if bias %}LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;{% endif %} SET LR3 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
{% for j in range(c) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slots[j] }} ; INC LR4 1{% if j == 0 %} ; SET LR12 LR1 ; DEC LR3 1{% elif j == 1 %} ; DEC LR12 2 ; DEC LR11 1{% endif %} ;;
{% endfor %}
{% macro tile(name, final) %}
{{ name }}:
    {% if bias %}MULT.VE LR1 CR1{% else %}MULT.EE LR0 CR0{% endif %} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; SET LR2 LR6 ; SUB LR13 LR13 LR1 ;;
{{ name }}_position:
{% for j in range(c) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if j == 0 %} ; INC LR2 1{% endif %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% if loop.last %} ; BLT.S LR2 LR12 {{ name }}_position{% endif %} ;;
{% endfor %}
{% for j in range(c) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if j == 0 %} ; INC LR2 1{% endif %}{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1{% if not final %} ; BGE.S LR13 LR8 {{ name }}{% else %} ; ADD LR10 LR3 CR1 ; BNE LR11 CR0 feature{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if out0_d1 >= 256 %}
    {{ tile('full_tile', false) }}
{% endif %}
    {{ tile('last_tile', true) }}
    SET LR5 LR10 ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
