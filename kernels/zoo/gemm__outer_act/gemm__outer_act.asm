{# Dot each input channel row against a channel's weights, accumulating
   directly into the corresponding spatial lane of the output row. #}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR6 CR0 ;;
spatial_row:
    SET LR7 CR0 ; SET LR8 CR0 ;;
pixel:
    SET LR9 LR4 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.coeff}} ; INC LR2 1 ;;
    INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.full}}.L ; LD.MULT R0 LR9 {{cr.coeff}} ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ;;
{% if k > 128 %}
chunk:
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.coeff}} ; INC LR2 1 ;;
    INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; LD.MULT R0 LR9 {{cr.coeff}} ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ;;
    BLT.S LR10 {{cr.chunks}} chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ;;
    INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 {{cr.width}} end_row ;;
    BLT.S LR7 {{cr.lanes}} pixel ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; SET LR7 CR0 ;;
    INC LR3 1 ; B pixel ;;
end_row:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{cr.height}} spatial_row ;;
    ADD LR4 LR4 {{cr.coeffstep}} ; INC LR5 1 ;;
    BLT.S LR5 {{cr.n}} channel ;;
    HALT ;;
