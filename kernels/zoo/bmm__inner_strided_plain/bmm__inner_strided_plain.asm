{# First draft: compute the bmm using scalar dot products, reading heads in place. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR4 {{ s0_b }} ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR5 LR1 ; SET LR6 LR13 ;;
row:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR10 ; SET LR7 LR2 ; SET LR8 {{ cr.cols }} ; SET LR9 CR0 ;;
    SET LR12 CR1 ;;
    INC LR12 1 ;;
    MULT.RC.VE LR3 CR1 0 LR10 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.tmp }} ;;
    DEC LR9 1 ;;
column:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR10 ;;
    MULT.RC.VV LR3 R1 0 LR10 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dotds }}.L ; ADD LR7 LR7 {{ cr.step0 }} ; INC LR9 1 ; DEC LR8 1 ; BNE LR8 CR1 column ;;
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR10 ; SET LR7 LR13 ;;
    LD.MULT R0 LR7 {{ cr.operand }} ;;
    MULT.RC.VV LR10 R0 0 LR10 {{ cr.outds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ;;
    SET LR7 LR13 ;;
    SUB LR7 LR7 LR6 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR7 {{ cr.operand }} ;;
    MULT.VE LR10 CR1 0 LR10 {{ cr.outds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.outds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR10 CR1 0 LR10 {{ cr.outds }}.L {{ cr.qf_out0 }}.L ; AGG.MAX.FIRST LR10 {{ cr.outds }}.L ;
    ACTIVATE.QUANTIZE identity {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ;;
    LD.MULT R1 LR10 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 {{ cr.log2e }} 0 LR10 {{ cr.outds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR15 {{ cr.log2e }} 0 LR10 {{ cr.outds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ; INC LR7 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.outds }}.L {{ cr.dotds }}.H {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.outds }}.L {{ cr.dotds }}.H ; AGG.SUM.FIRST LR10 {{ cr.outds }}.L ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR7 ; INC LR7 1 ;;
{% endfor %}
    SET LR7 CR1 ;;
    ACTIVATE.QUANTIZE reciprocal {{ cr.outds }}.H {{ cr.dotds }}.H {{ cr.tmp }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR15 0 LR10 {{ cr.outds }}.L {{ cr.dotds }}.H ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; ADD LR5 LR5 {{ cr.step0 }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR3 LR3 LR14 ; DEC LR4 1 ; BEQ LR4 CR1 done ;;
    BLT.S LR3 LR15 head ;;
    DEC LR3 128 ; INC LR1 1 ; INC LR2 1 ; B head ;;
done:
    HALT ;;
