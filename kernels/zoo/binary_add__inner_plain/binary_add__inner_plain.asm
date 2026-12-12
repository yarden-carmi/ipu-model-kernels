    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR2 CR0 ; SET LR11 CR0 ;;
    INC LR2 128 ;;
    SET LR10 LR2 ; SET LR13 CR0 ;;
    DEC LR10 1 ; SET LR14 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR9 LR14 ;;
xloop:
    SET LR3 CR0 ; SET LR1 LR9 ; SUB LR6 LR0 CR1 ;;
yloop:
    SET LR4 CR0 ; SET LR5 LR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
cloop:
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; ADD LR5 LR5 {{ cr.plane }} ;;
    MULT.EE LR2 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR4 1 ;;
    BNE LR6 LR10 notfull ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SUB LR6 LR0 CR1 ;;
    INC LR7 1 ;;
notfull:
    BGE.S LR4 {{ cr.channels }} channel_done ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; B cloop ;;
channel_done:
    ADD LR1 LR1 {{ cr.chunks }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.height }} yloop ;;
{% if (out0_d1 * out0_d2) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
{% endif %}
    INC LR8 1 ; INC LR11 1 ; BNE LR8 LR10 no_wrap ;;
    SET LR8 CR0 ; INC LR9 1 ;;
no_wrap:
    BLT.S LR11 {{ cr.width }} xloop ;;
    ADD LR14 LR14 LR12 ; INC LR13 1 ;;
    BLT.S LR13 LR15 batch ;;
    HALT ;;
