    {# in0 row 4*g+q = (d1 = g, chunk q of d3); out0 row 8*g+j: j<4 = chunk j (x k), j>=4 zero rows (pack 2 padding) #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR6 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
loop:
    MULT.VE LR0 {{ cr.k }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds80 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.k }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds80 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.k }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds80 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.k }} 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds80 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; INC LR1 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds80 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.last }} loop ;;
    HALT ;;
