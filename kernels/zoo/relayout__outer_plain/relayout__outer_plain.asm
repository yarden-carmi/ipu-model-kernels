{# Read un-packed rows directly: matching the output avoids unpacking lane moves. #}
{% macro copy(ds, loop=false, limit='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if loop %}; INC LR3 1 ; BLT.S LR3 {{ limit }} row {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if in0_d1 % 128 == 0 %}
row:
    {{ copy(cr.active, true, cr.last) }}
{% elif in0_d1 <= 128 %}
row:
    {{ copy(cr.tail, true, cr.last) }}
{% else %}
row:
    SET LR4 CR0 ;;
full:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_last }} full ;;
    {{ copy(cr.tail, true, cr.groups_last) }}
{% endif %}
    HALT ;;
