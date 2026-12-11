{# Both inputs use the consumer's packed layout, so each product is a row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SUB LR2 LR2 CR1 ;;
{% if out0_d1 * out0_d2 * ((out0_d3 + 63) // 64) * ((out0_d0 * 64 + 127) // 128) > 1 %}
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
