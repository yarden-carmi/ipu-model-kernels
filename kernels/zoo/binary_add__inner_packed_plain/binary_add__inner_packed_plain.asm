{% if const %}
    LD.LUT 0 {{cr.lut_exp2}} LR0 ;;
    LD.LUT 1 {{cr.lut_exp2}} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{cr.lut_exp2}} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{cr.lut_exp2}} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{cr.lut_exp2}} LR1 ; INC LR1 1 ;;
    LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.one}} LR0 ;;
    LD.MULT R1 LR0 {{cr.one}} ;;
    SET LR8 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 128 ; INC LR5 80 ;;
plane:
    SET LR3 CR0 ;;
pair:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR4 ;;
    MULT.EE LR4 {{cr.three}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.oddmask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR4 {{cr.three}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.oddmask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR10 pair ;;
    INC LR8 1 ; BLT.S LR8 LR11 plane ;;
    HALT ;;
{% else %}
    HALT ;;
{% endif %}
