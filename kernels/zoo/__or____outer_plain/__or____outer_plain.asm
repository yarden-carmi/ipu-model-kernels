    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
row:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.work_formats}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.work_formats}}.H {{cr.gate}} LR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.work_formats}}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.work_formats}}.H {{cr.sum}} LR0 ;;
    LD.MULT R0 LR0 {{cr.gate}} ;;
    MULT.VE LR0 {{cr.highgain}} 0 LR0 {{cr.full}}.L {{cr.work_formats}}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.work_formats}}.L {{cr.gate}} LR0 ; LD.MULT R0 LR0 {{cr.sum}} ;;
    MULT.VE LR0 {{cr.highgain}} 0 LR0 {{cr.full}}.L {{cr.work_formats}}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.work_formats}}.L {{cr.sum}} LR0 ; LD.MULT R0 LR0 {{cr.gate}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.work_formats}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{cr.sum}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.work_formats}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.work_formats}}.L {{cr.gate}} LR0 ;;
    LD.MULT R0 LR0 {{cr.gate}} ;;
    MULT.VE LR0 {{cr.sixth}} 0 LR0 {{cr.full}}.L {{cr.work_formats}}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    BEQ LR4 {{lr.chunks}} tail ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    BEQ LR0 CR0 next ;;
tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ; SET LR4 CR0 ;;
next:
    INC LR1 1 ;;
    BLT.S LR1 {{lr.rows}} row ;;
    HALT ;;
