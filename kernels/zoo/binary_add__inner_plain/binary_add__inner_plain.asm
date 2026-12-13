    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R1 LR0 {{cr.bias}} ;;
    SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR4 128 ; DEC LR6 1 ;;
line:
    SET LR5 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% if in0_d3 > 128 %}
chunk:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    MULT.VE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR2 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ; INC LR6 1 ; INC LR5 1 ; BLT.S LR5 LR9 chunk ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    MULT.VE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR6 ; INC LR6 1 ; INC LR3 1 ; BLT.S LR3 LR8 line ;;
    HALT ;;
