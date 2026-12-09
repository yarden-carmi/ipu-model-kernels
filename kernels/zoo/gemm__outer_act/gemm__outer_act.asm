    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR6 LR2 ; SET LR8 LR5 ;;
    DEC LR8 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% for c in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% endif %}
{% endfor %}
    SET LR5 LR8 ; INC LR4 1 ; INC LR7 1 ;;
    INC LR5 1 ; BEQ LR4 {{ cr.nlast }} final_channel ;;
    BLT.S LR7 {{ cr.lanes }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 CR0 ; B channel ;;
final_channel:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR2 LR6 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.pixels }} pixel ;;
    HALT ;;
