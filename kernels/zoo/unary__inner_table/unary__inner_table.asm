{% macro lut_row(i) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endmacro %}

    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR13 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.input_active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ cr.output_active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; HALT ;;
