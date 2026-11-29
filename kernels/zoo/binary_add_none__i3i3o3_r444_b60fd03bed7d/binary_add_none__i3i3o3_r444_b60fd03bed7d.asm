{% if (out0_d0 * out0_d2 * out0_d3) % 128 == 0 %}
    SET LR6 CR13 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d1 * ((out0_d0 * out0_d2 * out0_d3 + 127) // 128) > 1 %}
row:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.rows }} row ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; HALT ;;
{% else %}
{% macro add(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ;;
{% endmacro %}
    SET LR6 CR13 ;;
channel:
    SET LR3 CR1 ;;
{% if (out0_d0 * out0_d2 * out0_d3) > 128 %}
full:
    {{ add('CR15.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.width }} full ;;
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
