    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.heads }}.L ; DEC LR5 1 ;;
head:
    SET LR7 {{ cr.widths }}.H ;;
query:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 CR1 ;;
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scaled }} ;;
tile:
    ADD LR9 LR3 LR8 ; SET LR10 CR0 ;;
    DEC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.sizes }}.L ;;
    SET LR11 {{ cr.headsteps }}.L ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    DEC LR11 2 ;;
dot:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR10 1 ; ADD LR9 LR9 {{ cr.sizes }}.L ; BLT.S LR10 LR11 dot ;;
dot_done:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR10 1 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.sizes }}.L tile ;;
    INC LR1 1 ; DEC LR7 1 ; BNE LR7 CR1 query ;;
    ADD LR3 LR3 {{ cr.headsteps }}.H ; DEC LR6 1 ; BNE LR6 CR1 head ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 {{ cr.heads }}.H ;;
    SET LR13 CR0 ; SET LR7 {{ cr.sizes }}.L ; SET LR8 {{ cr.sizes }}.L ;;
    INC LR13 128 ; DEC LR8 1 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    SET LR9 LR7 ; SET LR10 CR0 ;;
    INC LR9 1 ; INC LR10 124 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.sizes }}.H {{ cr.qf_out0 }}.L {{ cr.scaled }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.scaled }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
softmax_tiny:
    MULT.EE LR0 CR1 0 LR0 {{ cr.sizes }}.H {{ cr.qf_out0 }}.L ; ACC.SUB ; DEC LR10 1 ; BNE LR10 CR1 softmax_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.sizes }}.H {{ cr.qf_out0 }}.L {{ cr.scaled }} LR9 ;;
softmax_row:
    SET LR3 LR1 ; SET LR4 CR0 ;;
    LD.MULT R0 LR3 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; AGG.MAX.FIRST LR0 {{ cr.widths }}.L ; INC LR3 1 ; INC LR4 1 ;;
softmax_max:
    LD.MULT R0 LR3 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; AGG.MAX LR0 {{ cr.widths }}.L ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR8 softmax_max ;;
    ACTIVATE.QUANTIZE relu {{ cr.sizes }}.H {{ cr.qf_out0 }}.L {{ cr.scaled }} LR7 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    SET LR3 LR1 ; SET LR4 CR0 ; LD.MULT R1 LR7 {{ cr.scaled }} ;;
softmax_exp:
    LD.MULT R0 LR3 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.scaled }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.scaled }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.scaled }} LR4 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR8 softmax_exp ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR4 ; INC LR4 1 ;;
{% endfor %}
    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.scaled }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.widths }}.L ; INC LR4 1 ;;
softmax_sum:
    LD.MULT R0 LR4 {{ cr.scaled }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR0 {{ cr.widths }}.L ; INC LR4 1 ; BLT.S LR4 LR8 softmax_sum ;;
    ACTIVATE.QUANTIZE reciprocal {{ cr.sizes }}.H {{ cr.qf_out0 }}.L {{ cr.scaled }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.scaled }} ; SET LR4 CR0 ; SET LR3 LR1 ;;
    LD.MULT R0 LR9 {{ cr.scaled }} ;;
softmax_normalize:
    LD.MULT.CYCLIC LR4 {{ cr.scaled }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR8 softmax_normalize ;;
    ADD LR1 LR1 {{ cr.sizes }}.L ; DEC LR6 1 ; BNE LR6 CR1 softmax_row ;;
    HALT ;;
