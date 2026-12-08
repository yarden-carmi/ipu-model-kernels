{% set pack = [1, 128 // out0_d3]|max %}
{% set groups = (out0_d2 + pack - 1) // pack %}
{% macro row(store, branch='', counter='') %}
    MULT.VE LR0 CR1 0 LR0 CR10.L CR5.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 CR3 LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 CR10.L CR6.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ store }}.L CR7.L CR4 LR6 ; INC LR6 1 ; INC LR5 1 ; LD.MULT R0 LR5 CR2 {% if counter %}; INC {{ counter }} 1{% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
plane:
{% if groups > 1 %}
{% if groups <= 33 %}
{% for i in range(groups - 1) %}
    {{ row('CR9') }}
{% endfor %}
{% else %}
    SET LR8 CR0 ;;
group:
    {{ row('CR9', 'BLT.S LR8 CR13 group', 'LR8') }}
{% endif %}
{% endif %}
    {{ row('CR12', 'BLT.S LR9 CR8 plane', 'LR9') }}
    HALT ;;
