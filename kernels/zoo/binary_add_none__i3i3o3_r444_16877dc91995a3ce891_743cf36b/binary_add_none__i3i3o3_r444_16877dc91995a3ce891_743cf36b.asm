{% if out0_d2 > 128 // out0_d3 and out0_d2 % (128 // out0_d3) != 0 %}
{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    INC LR3 128 ;;
full:
    {{ row(cr.mask ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.plane_last }} full ;;
    {{ row(cr.tail ~ '.L') }}
    SET LR2 CR0 ; SET LR4 LR1 ; INC LR1 1 ; BLT.S LR4 {{ cr.total_last }} full ;;
    HALT ;;
{% else %}
{% macro first() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR4 1 ;;
{% endmacro %}
    SET LR4 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3)) > 1 %}
loop:
    {{ first() }}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop ;;
{% endif %}
    {{ first() }}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
{% endif %}
