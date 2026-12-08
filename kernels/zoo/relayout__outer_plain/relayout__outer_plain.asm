{% macro copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
outer:
{% if (in0_d1 + 127) // 128 <= 32 %}
{% for i in range((in0_d1 + 127) // 128 - 1) %}
    {{ copy(cr.active) }} ;;
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
inner:
    {{ copy(cr.active) }} ; INC LR4 1 ; BLT.S LR4 {{ cr.chunklast }} inner ;;
{% endif %}
{% if in0_d0 * in0_d2 * in0_d3 == 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    {{ copy(cr.tail) }} ; BLT.S LR2 {{ cr.last }} outer ;;
    HALT ;;
{% endif %}
