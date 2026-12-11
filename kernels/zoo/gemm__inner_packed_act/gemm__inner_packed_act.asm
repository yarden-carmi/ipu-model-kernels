{# Scalar dot products accumulated directly into the output height lanes. #}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
column:
    SET LR11 CR0 ; SET LR12 CR0 ;;
output_channel:
    SET LR1 LR10 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
height:
    SET LR8 LR12 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR14 {{ cr.one }}.L ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR14 {{ cr.one }}.L ; INC LR8 1 ;;
dot:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.one }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR14 {{ cr.one }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.one }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR14 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR8 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.k }} dot ;;
    INC LR14 1 ; INC LR15 1 ; ADD LR1 LR1 {{ cr.width }} ;;
    BLT.S LR1 {{ cr.group }} no_wrap ;;
    SET LR1 LR10 ; INC LR2 1 ;;
no_wrap:
    {% if in0_d2 > 128 %}BEQ LR14 {{ lr.lanes }} store_full ;;{% endif %}
    BLT.S LR15 {{ cr.height }} height ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    B next_channel ;;
{% if in0_d2 > 128 %}
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR14 CR0 ;;
    BLT.S LR15 {{ cr.height }} height ;;
{% endif %}
next_channel:
    ADD LR12 LR12 {{ cr.k }} ; INC LR11 1 ;;
    ADD LR12 LR12 {{ cr.k }} ;;
    INC LR12 2 ; BLT.S LR11 {{ cr.n }} output_channel ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.width }} column ;;
    HALT ;;
