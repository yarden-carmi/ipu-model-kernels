{% set nch = (out0_d1 + 127) // 128 %}
{% set sm = in0_d1 % 128 %}
{% set om = 128 - sm %}
{% set extra = in0_d1 // 128 - (nch - 1) %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
row:
    ADD LR6 LR2 CR1 ;;
    BLT.S LR6 {{ cr.in0rows }} ok ;;
    SET LR6 LR2 ;;
ok:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ; SET LR7 CR0 ; SET LR8 LR3 ;;
    INC LR7 128 ; INC LR8 128 ;;
lane:
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; DEC LR8 1 ; DEC LR7 1 ; BNE LR7 CR1 lane ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    BGE.S LR4 {{ cr.last_chunk }} tailrow ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B bk ;;
tailrow:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
bk:
    BGE.S LR4 {{ cr.last_chunk }} newd2 ; INC LR1 1 ;;
    INC LR4 1 ; INC LR2 1 ; B cont ;;
newd2:
    SET LR4 CR0 ;;
{% if extra > 0 %}
    INC LR2 {{ extra }} ;;
{% endif %}
    BGE.S LR3 {{ cr.om }} carry ;;
    INC LR3 {{ sm }} ; B cont ;;
carry:
    DEC LR3 {{ om }} ; INC LR2 1 ;;
cont:
    BLT.S LR1 {{ cr.real }} row ;;
    HALT ;;
