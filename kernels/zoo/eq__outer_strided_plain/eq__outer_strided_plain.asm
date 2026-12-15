    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 129 ; SET LR3 CR0 ;;
    INC LR3 130 ; DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{cr.lut_exp2}} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR3 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
xloop:
    SET LR10 LR5 ; SET LR13 CR0 ;;
chunk:
    SET LR6 LR10 ; SET LR7 LR4 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    INC LR13 1 ;;
    BLT.S LR13 {{cr.chunks}} gather ;;
    SET LR12 CR0 ;;
    INC LR12 {{ out0_d1 - ((out0_d1 + 127) // 128 - 1) * 128 }} ;;
gather:
    LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR7 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR15 {{cr.in1}} ;;
    MULT.EE LR8 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR2 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR7 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR15 {{cr.in1}} ;;
    MULT.EE LR8 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ; LD.MULT R0 LR3 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR8 ;;
    INC LR8 1 ; INC LR9 1 ; ADD LR7 LR7 {{cr.factors}}.H ;;
    INC LR0 128 ;;
    BLT.S LR7 LR0 no_channel_wrap ;;
    DEC LR7 128 ; INC LR6 1 ;;
no_channel_wrap:
    SET LR0 CR0 ;;
    BLT.S LR9 {{cr.factors}}.L no_y_wrap ;;
    SET LR9 CR0 ; SET LR7 LR4 ; INC LR6 {{ in0_d3 * ((in0_d1 + 127) // 128) }} ;;
no_y_wrap:
    BLT.S LR8 LR12 gather ;;
    SET LR8 CR0 ;;
collect:
    LD.MULT R0 LR8 {{cr.work}} ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.full}}.H ;;
    INC LR8 1 ;;
    BLT.S LR8 LR12 collect ;;
    BEQ LR13 {{cr.chunks}} last ;;
    ACTIVATE.QUANTIZE relu {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR15 ;;
    INC LR15 1 ; ADD LR10 LR10 LR11 ;;
    BEQ CR0 CR0 chunk ;;
last:
    ACTIVATE.QUANTIZE relu {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR15 ;;
    INC LR15 1 ; INC LR14 1 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.factors}}.H next_x ;;
    SET LR4 CR0 ; INC LR5 {{ (in0_d1 + 127) // 128 }} ;;
next_x:
    BLT.S LR14 {{cr.width}} xloop ;;
    HALT ;;
