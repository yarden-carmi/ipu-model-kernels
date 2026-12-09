    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 LR2 ; SET LR7 CR0 ; SET LR9 CR0 ;;
pixel:
    SET LR8 LR5 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% for c in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full_ds }}.L ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.in0 }}{% else %}; INC LR9 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% endif %}
{% endfor %}
    INC LR7 1 ; BEQ LR9 {{ cr.width }} final_pixel ;;
    BLT.S LR7 {{ cr.lanes }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR7 CR0 ; B pixel ;;
final_pixel:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR5 LR8 ;;
    INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.nlast }} channel ;;
    ADD LR2 LR2 {{ cr.pixels }} ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
