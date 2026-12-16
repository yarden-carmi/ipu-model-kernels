    SET LR0 LR15 ; SET LR1 CR0 ;;
    DEC LR0 1 ; INC LR1 131 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
outer:
    SET LR8 CR0 ; SET LR14 LR5 ;;
chunk:
    SET LR9 LR14 ; SET LR10 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ;;
    INC LR2 128 ; INC LR8 1 ;;
    BLT.S LR8 {{cr.chunks}} gather ;;
    SET LR2 CR0 ;;
    INC LR2 {{out0_d1}} ;;
    DEC LR2 {{ (out0_d1 - 1) // 128 * 128 }} ;;
gather:
{% macro compare(gain, base) %}
    LD.MULT R0 LR9 {{cr.in0}} ;;
    MULT.EE LR7 {{gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{cr.in1}} ;;
    SET LR1 CR0 ;;
    INC LR1 {{base}} ;;
    MULT.EE LR10 {{gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ; LD.MULT R0 LR9 {{cr.in0}} ;;
    MULT.EE LR7 {{gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{cr.in1}} ; INC LR1 1 ;;
    MULT.EE LR10 {{gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR1 ;;
{% endmacro %}
    {{ compare(cr.gain, 129) }}
    {{ compare(cr.gain_low, 132) }}
    SET LR1 CR0 ;;
    INC LR1 131 ; LD.MULT R0 LR1 {{cr.work}} ;;
    DEC LR1 1 ; MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.work}} ;;
    DEC LR1 1 ; MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; LD.MULT R0 LR1 {{cr.work}} ;;
    INC LR1 3 ; MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; LD.MULT R0 LR1 {{cr.work}} ;;
    INC LR1 1 ; MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{cr.full}}.L {{cr.qf_in0}}.L {{cr.work}} LR10 ; INC LR9 {{ (out0_d2 // in0_d3) * in0_d2 * ((in0_d3 + 127) // 128) }} ;;
    INC LR10 1 ; INC LR13 1 ;;
    SET LR1 CR0 ;;
    INC LR1 {{ out0_d1 // in0_d2 }} ;;
    BLT.S LR13 LR1 gather_next ;;
    SET LR13 CR0 ; SUB LR9 LR9 LR12 ;;
gather_next:
    BLT.S LR10 LR2 gather ;;
    SET LR10 CR0 ;;
    LD.MULT R0 LR10 {{cr.work}} ;;
    DEC LR2 1 ;;
collect:
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR13 {{cr.full}}.H ; SET LR13 LR10 ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.work}} ; BLT.S LR10 LR2 collect ;;
    SET LR1 CR0 ;;
    INC LR1 131 ; LD.MULT R0 LR1 {{cr.work}} ;;
    MULT.VE LR0 {{cr.epsilon}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ;;
    BEQ LR8 {{cr.chunks}} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('relu') }} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; INC LR14 {{ (128 // (out0_d1 // in0_d2)) * ((in0_d3 + 127) // 128) }} ;;
    BEQ CR0 CR0 chunk ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('relu') }} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; INC LR6 1 ;;
    BEQ LR4 {{cr.width}} done ;;
    INC LR5 {{ in0_d2 * ((in0_d3 + 127) // 128) }} ;;
    SET LR1 CR0 ;;
    INC LR1 {{ out0_d2 // in0_d3 }} ;;
    BLT.S LR6 LR1 outer ;;
    SET LR6 CR0 ; INC LR7 1 ; DEC LR5 {{ (out0_d2 // in0_d3) * in0_d2 * ((in0_d3 + 127) // 128) }} ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
    BLT.S LR7 LR1 outer ;;
    SET LR7 CR0 ; INC LR5 1 ;;
    BEQ CR0 CR0 outer ;;
done:
    HALT ;;
