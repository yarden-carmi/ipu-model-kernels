    SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.const0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% if out0_d0 * ((out0_d1 + 127) // 128) > 1 %}
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.rows }} loop ;;
{% endif %}
    HALT ;;
