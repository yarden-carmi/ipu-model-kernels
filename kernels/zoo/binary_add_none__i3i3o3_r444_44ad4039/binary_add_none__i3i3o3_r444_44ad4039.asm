{% if (out0_d2 * out0_d3) % 128 == 0 or out0_d2 * out0_d3 <= 128 %}
{% set mask = 'CR15.L' if (out0_d2 * out0_d3) % 128 == 0 else cr.tail ~ '.L' %}
{% macro first() %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
{% endmacro %}
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 * out0_d3 + 127) // 128) > 1 %}
row:
    {{ first() }}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} row ;;
{% endif %}
    {{ first() }}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; HALT ;;
{% else %}
    INC LR3 128 ;;
row_partial:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR4 LR1 ; BEQ LR2 {{ cr.plane_rows }} partial_tail ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; B row_partial ;;
partial_tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR2 CR0 ; INC LR1 1 ; BLT.S LR1 {{ cr.last }} row_partial ;;
    HALT ;;
{% endif %}
