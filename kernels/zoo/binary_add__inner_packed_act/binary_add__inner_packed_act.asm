{# A common width-packed layout avoids an input transpose and packs adjacent
   spatial rows into lanes; all three tensors use the same row order. #}
{% set pack = [1, 128 // out0_d3]|max %}
{% set groups = (out0_d2 + pack - 1) // pack %}
{% macro row(store, branch='', counter='') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if counter %}; INC {{ counter }} 1{% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
plane:
{% if groups > 1 %}
{% if groups <= 33 %}
{% for i in range(groups - 1) %}
    {{ row(cr.packed_mask) }}
{% endfor %}
{% else %}
    SET LR8 CR0 ;;
group:
    {{ row(cr.packed_mask, 'BLT.S LR8 ' ~ cr.group_bound ~ ' group', 'LR8') }}
{% endif %}
{% endif %}
    {{ row(cr.packed_tail, 'BLT.S LR9 ' ~ cr.plane_bound ~ ' plane', 'LR9') }}
    HALT ;;
