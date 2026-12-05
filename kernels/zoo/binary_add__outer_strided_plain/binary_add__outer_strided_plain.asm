{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; INC LR2 128 ;;
row:
{% for i in range((out0_d2 + 127) // 128) %}
    {{ add(cr.tail ~ '.L' if i == (out0_d2 - 1) // 128 else 'CR15.L') }}
{% endfor %}
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
