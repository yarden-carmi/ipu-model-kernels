    SET LR1 CR0 ;;
chunk:
    SET LR2 LR1 ; SET LR3 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; ADD LR2 LR2 {{ cr.stride }} ; INC LR3 1 ;;
{% if rows > 1 %}
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ADD LR2 LR2 {{ cr.stride }} ; INC LR3 1 ; BLT.S LR3 {{ cr.row_limit }} row ;;
{% endif %}
{% if columns % 128 != 0 and columns > 128 %}
    BEQ LR1 {{ cr.chunk_limit }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    BEQ CR0 CR0 stored ;;
last_chunk:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% if columns % 128 != 0 and columns > 128 %}
stored:
{% endif %}
    INC LR1 1 ; BLT.S LR1 {{ cr.chunk_limit }} chunk ;;
    HALT ;;
