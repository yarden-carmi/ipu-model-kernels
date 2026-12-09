    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
row:
    SET LR6 CR0 ; SET LR11 LR10 ;;
chunk:
    SET LR2 CR0 ; SET LR3 LR11 ; SET LR4 LR9 ;;
gather:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; ADD LR3 LR3 {{ cr.step }} ;;
    INC LR2 1 ; ADD LR4 LR4 {{ cr.remainder }} ;;
    BLT.S LR4 {{ cr.limit }} normalized ;;
    DEC LR4 128 ; INC LR3 1 ;;
normalized:
    BLT.S LR2 {{ cr.limit }} gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR7 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR1 1 ; INC LR6 1 ; ADD LR11 LR11 {{ cr.width }} ;;
    BLT.S LR6 {{ cr.chunks }} chunk ;;
    INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.limit }} row_next ;;
    SET LR9 CR0 ; INC LR10 1 ;;
row_next:
    BLT.S LR5 {{ cr.width }} row ;;
{% if out0_d1 % 16 != 0 %}
pad:
    SET LR7 LR1 ; ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 1 ; BLT.S LR1 LR15 pad ;;
{% endif %}
    HALT ;;
