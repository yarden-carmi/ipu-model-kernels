    SET LR0 LR15 ; SET LR1 CR0 ;;
    DEC LR0 1 ;;
    INC LR1 131 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
outer:
    SET LR9 LR7 ; SET LR10 CR0 ;;
chunk:
    SET LR14 LR9 ; SET LR15 CR0 ;;
    SET LR2 CR0 ;;
    INC LR2 128 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{cr.chunks}} gather ;;
    SET LR2 {{cr.out0_d1}} ;;
    DEC LR2 {{ (out0_d1 - 1) // 128 * 128 }} ;;
gather:
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR15 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{cr.in1}} ;;
    SET LR1 CR0 ;;
    INC LR1 129 ;;
    MULT.EE LR8 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    MULT.EE LR8 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{cr.in0}} ; INC LR1 1 ;;
    MULT.EE LR15 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    MULT.EE LR15 {{cr.gain_low}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{cr.in1}} ;;
    INC LR1 2 ;;
    MULT.EE LR8 {{cr.gain_low}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    MULT.EE LR8 {{cr.gain_low}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{cr.in0}} ; INC LR1 1 ;;
    MULT.EE LR15 {{cr.gain_low}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    DEC LR1 3 ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.work}} ; DEC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; LD.MULT R0 LR1 {{cr.work}} ; DEC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ;;
    INC LR1 3 ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; SET LR1 CR0 ;;
    INC LR1 131 ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR1 {{cr.full}}.H ; SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE relu {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR15 ; ADD LR14 LR14 LR12 ;;
    INC LR15 1 ;;
    BLT.S LR15 LR2 gather ;;
    SET LR15 CR0 ;;
collect:
    LD.MULT R0 LR15 {{cr.work}} ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR15 {{cr.full}}.H ;;
    INC LR15 1 ;;
    BLT.S LR15 LR2 collect ;;
    BEQ LR10 {{cr.chunks}} last ;;
    ACTIVATE.QUANTIZE relu {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ;;
    SET LR14 LR12 ;;
    {% for i in range(7) %}ADD LR14 LR14 LR14 ;;{% endfor %}
    ADD LR9 LR9 LR14 ;;
    BEQ CR0 CR0 chunk ;;
last:
    ACTIVATE.QUANTIZE relu {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; INC LR8 1 ;;
    BLT.S LR4 LR11 nowrapx ;;
    SET LR8 CR0 ; SET LR4 CR0 ; INC LR5 1 ;;
    SET LR6 CR0 ; INC LR7 1 ;;
    SET LR14 CR0 ;;
batchstep:
    ADD LR7 LR7 LR12 ; INC LR14 1 ;;
    BLT.S LR14 {{cr.out0_d1}} batchstep ;;
    SUB LR7 LR7 LR12 ;;
    BLT.S LR5 LR13 outer ;;
    HALT ;;
nowrapx:
    INC LR6 1 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR6 LR14 outer ;;
    SET LR6 CR0 ; SET LR8 CR0 ; INC LR7 1 ;;
    BEQ CR0 CR0 outer ;;
