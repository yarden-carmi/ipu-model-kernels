    SET LR0 CR0 ; LD.LUT 0 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{cr.lut_rsqrt}} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE rsqrt CR15.L {{cr.qf_out0}}.L {{cr.seed}} LR0 ;;
    LD.MULT R1 LR0 {{cr.seed}} ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ;;
outer:
    SET LR5 CR0 ; SET LR6 LR1 ;;
inner:
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD ;;
{% if in0_d1 % 128 %}
    INC LR5 1 ; BLT.S LR5 {{lr.blocks_minus_one}} full ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.channel_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    BEQ CR0 CR0 next ;;
full:
{% else %}
    INC LR5 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0}} CR15.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
next:
    INC LR3 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR5 {{lr.blocks}} inner ;;
    ADD LR1 LR1 {{lr.input_step}} ; INC LR4 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR4 {{lr.spatial}} outer ;;
    HALT ;;
