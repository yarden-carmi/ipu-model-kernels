{# Inputs use the output's packed layout to avoid a lane transpose. #}
{% macro row(mask, branch='', counter='', preload=true) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR7 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if counter %}; INC {{ counter }} 1{% endif %}{% if preload %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %}{% if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% set groups = (out0_d2 + 3) // 4 %}
plane:
{% if groups <= 32 %}
{% for i in range(groups - 1) %}
    {{ row(cr.packed_mask) }}
{% if out0_d3 * 4 > 128 %}
    {{ row(cr.packed_mask2) }}
{% endif %}
{% endfor %}
{% else %}
    SET LR8 CR0 ;;
groups:
{% if out0_d3 * 4 > 128 %}
    {{ row(cr.packed_mask) }}
    {{ row(cr.packed_mask2, 'BLT.S LR8 ' ~ cr.group_bound ~ ' groups', 'LR8') }}
{% else %}
    {{ row(cr.packed_mask, 'BLT.S LR8 ' ~ cr.group_bound ~ ' groups', 'LR8') }}
{% endif %}
{% endif %}
{% if out0_d3 * 4 > 128 %}
    {{ row(cr.packed_tail) }}
    {{ row(cr.packed_tail2, 'BLT.S LR9 ' ~ cr.plane_bound ~ ' plane', 'LR9') }}
{% else %}
    {{ row(cr.packed_tail, 'BLT.S LR9 ' ~ cr.plane_bound ~ ' plane', 'LR9') }}
{% endif %}
    HALT ;;
