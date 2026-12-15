    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR4 128 ;;
row:
    SET LR5 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR6 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR15.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; LD.MULT R1 LR2 {{cr.operand}} ; INC LR5 1 ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{cr.qf_operand}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out1 | default('identity')}} CR15.L {{cr.qf_out1}}.L {{cr.out1}} LR6 ; INC LR2 1 ; BLT.S LR5 {{cr.inblocks}} chunk ;;
    INC LR3 1 ; BLT.S LR3 {{cr.inrows}} extra ;;
extra:
    LD.MULT R1 LR2 {{cr.base}} ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{cr.qf_base}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; LD.MULT R1 LR2 {{cr.operand}} ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{cr.qf_operand}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out1 | default('identity')}} {{cr.tail}}.H {{cr.qf_out1}}.L {{cr.out1}} LR2 ;;
    INC LR2 1 ; BLT.S LR3 {{cr.inrows}} row ;;
    SET LR5 CR0 ;;
last:
    LD.MULT R1 LR2 {{cr.base}} ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{cr.qf_base}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR15.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; LD.MULT R1 LR2 {{cr.operand}} ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{cr.qf_operand}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out1 | default('identity')}} CR15.L {{cr.qf_out1}}.L {{cr.out1}} LR2 ; INC LR5 1 ;;
    INC LR2 1 ; BLT.S LR5 {{cr.outblocks}} last ;;
    HALT ;;
