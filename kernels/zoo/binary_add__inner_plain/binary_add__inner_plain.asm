{% macro group() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.m0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.limit }} loop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
    {{ group() }}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.m0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
