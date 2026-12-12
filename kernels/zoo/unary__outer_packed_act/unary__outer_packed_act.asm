{% set chunks = (in0_d1 * 2 + 127) // 128 %}
{% macro row(ds, prefetch=true, branch=false, inner='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if prefetch %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% endif %}{% if branch %}; INC LR3 1 ; BLT.S LR3 LR15 rows{% endif %}{% if inner %}; INC LR4 1 ; BLT.S LR4 LR14 {{ inner }}{% endif %} ;;
{% endmacro %}
{% macro group(last=false) %}
{% if chunks > 32 %}
    SET LR4 CR0 ;;
inner_{{ 'last' if last else 'loop' }}:
    {{ row(cr.full, true, false, 'inner_last' if last else 'inner_loop') }}
    {{ row(cr.tail, not last, not last) }}
{% else %}
{% for i in range(chunks) %}
    {{ row(cr.tail if loop.last else cr.full, not (last and loop.last), not last and loop.last) }}
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d3 * ((in0_d2 + 1) // 2) > 1 %}
rows:
    {{ group() }}
{% endif %}
    {{ group(true) }}
    HALT ;;
