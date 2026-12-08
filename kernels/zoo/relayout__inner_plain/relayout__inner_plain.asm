{% macro copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
{% if (in0_d3 + 127) // 128 <= 32 %}
{% for i in range((in0_d3 + 127) // 128) %}
    {{ copy(cr.regular_tail if loop.last else cr.active) }} {% if loop.last %}; INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} plane {% endif %};;
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk:
    {{ copy(cr.active) }} ; INC LR4 1 ; BLT.S LR4 {{ cr.group_last }} chunk ;;
    {{ copy(cr.regular_tail) }} ; INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} plane ;;
{% endif %}
    HALT ;;
