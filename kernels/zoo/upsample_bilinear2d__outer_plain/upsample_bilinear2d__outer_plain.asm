    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
yloop:
    SET LR4 LR3 ;;
    BNE LR6 CR0 yplus ;;
    BEQ LR3 CR0 yready ;;
    DEC LR4 {{ in0_d3 }} ; B yready ;;
yplus:
    BEQ LR3 {{ cr.ylim }} yready ;;
    INC LR4 {{ in0_d3 }} ;;
yready:
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
xloop:
    SET LR13 LR12 ;;
    BNE LR14 CR0 xplus ;;
    BEQ LR12 CR0 xready ;;
    DEC LR13 1 ; B xready ;;
xplus:
    BEQ LR12 {{ cr.xlim }} xready ;;
    INC LR13 1 ;;
xready:
    SET LR8 LR2 ; SET LR9 LR2 ; SET LR10 LR3 ;;
    INC LR9 128 ; ADD LR10 LR10 LR12 ; SET LR11 LR3 ;;
    ADD LR11 LR11 LR13 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.k9 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; SET LR10 LR4 ; SET LR11 LR4 ;;
    MULT.EE LR9 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; ADD LR10 LR10 LR12 ; ADD LR11 LR11 LR13 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR8 {{ cr.k3 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT R1 LR11 {{ cr.in0 }} ;;
    MULT.EE LR9 {{ cr.k1 }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ; INC LR15 1 ; INC LR14 1 ;;
    BNE LR14 CR1 xadvance ;; B xnext ;;
xadvance:
    SET LR14 CR0 ; INC LR12 1 ;;
xnext:
    BLT.S LR15 {{ cr.owlimit }} xloop ;;
    SET LR14 CR0 ;; INC LR14 128 ;;
    BNE LR7 LR14 nostore ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR7 CR0 ;;
nostore:
    INC LR5 1 ; INC LR6 1 ;;
    BNE LR6 CR1 advance ;; B ynext ;;
advance:
    SET LR6 CR0 ; INC LR3 {{ in0_d3 }} ;;
ynext:
    BLT.S LR5 {{ cr.outrows }} yloop ;;
    INC LR2 1 ;; BLT.S LR2 {{ cr.totalchannels }} channel ;;
    HALT ;;
