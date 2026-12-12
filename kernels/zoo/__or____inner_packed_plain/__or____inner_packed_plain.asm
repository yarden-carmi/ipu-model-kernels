{# The two clamps are materialized because the sign gates are consumed separately. #}
    SET LR0 CR0 ; SET LR1 CR0 ;;
row:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR0 ;;
    LD.MULT R0 LR0 {{cr.work}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.gate}} LR0 ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR0 ; LD.MULT R0 LR0 {{cr.gate}} ;;
    MULT.VE LR0 {{cr.gain2}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.gate}} LR0 ; LD.MULT R0 LR0 {{cr.work}} ;;
    MULT.VE LR0 {{cr.gain2}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR0 ; LD.MULT R0 LR0 {{cr.gate}} ;;
    MULT.VE LR0 {{cr.sixth}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{cr.work}} ;;
    MULT.VE LR0 {{cr.sixth}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{cr.rows}} row ;;
    HALT ;;
