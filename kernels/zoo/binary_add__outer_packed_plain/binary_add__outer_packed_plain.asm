{% macro fast(mask, prefetch, branch='', pre='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} {% if pre %}; {{ pre }}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
{% set per = (2 * out0_d2 + 127) // 128 %}
{% set groups_total = out0_d0 * out0_d1 * ((out0_d3 + 1) // 2) %}
    SET LR2 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if groups_total > 1 %}
group_loop:
{% for i in range(per) %}
{% set mask = cr.tail_ds if loop.last else 'CR15' %}
{% if loop.last %}
    {{ fast(mask, true, 'BLT.S LR2 ' ~ cr.penultimate_group ~ ' group_loop', 'INC LR2 1') }}
{% else %}
    {{ fast(mask, true) }}
{% endif %}
{% endfor %}
{% endif %}
{% for i in range(per) %}
{% set mask = cr.tail_ds if loop.last else 'CR15' %}
{% if groups_total > 1 %}
{% set prefetch = not loop.last %}
{% else %}
{% set prefetch = not loop.last %}
{% endif %}
{% if loop.last %}
    {{ fast(mask, false, 'HALT') }}
{% else %}
    {{ fast(mask, prefetch) }}
{% endif %}
{% endfor %}
