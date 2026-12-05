    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;; SET LR8 CR0 ;;
xloop:
    SET LR6 LR5 ;;
    BNE LR8 CR0 xplus ;;
    BEQ LR5 CR0 xready ;;
    DEC LR6 1 ; B xready ;;
xplus:
    BEQ LR5 {{ cr.last_x }} xready ;;
    INC LR6 1 ;;
xready:
    SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR12 LR2 ; SET LR13 LR2 ;; INC LR13 128 ;;
yloop:
    SET LR4 LR3 ;;
    BNE LR9 CR0 yplus ;;
    BEQ LR3 CR0 yready ;;
    SUB LR4 LR4 {{ cr.width }} ; B yready ;;
yplus:
    BEQ LR3 {{ cr.last_y }} yready ;;
    ADD LR4 LR4 {{ cr.width }} ;;
yready:
    ADD LR10 LR3 LR5 ; ADD LR11 LR3 LR6 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR12 {{ cr.k9 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ;;
    ADD LR10 LR4 LR5 ; ADD LR11 LR4 LR6 ;;
    MULT.EE LR13 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR12 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR13 {{ cr.k1 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ; INC LR9 1 ;;
    BEQ LR9 CR1 ynext ;;
    SET LR9 CR0 ; ADD LR3 LR3 {{ cr.width }} ;;
ynext:
    BLT.S LR7 {{ cr.out_h }} yloop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR2 1 ;;
    INC LR1 1 ;;
    BLT.S LR2 {{ cr.channels_n }} channel ;;
    INC LR8 1 ;;
    BEQ LR8 CR1 xnext ;;
    SET LR8 CR0 ; INC LR5 1 ;;
xnext:
    BLT.S LR1 LR14 xloop ;;
    HALT ;;
