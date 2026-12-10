    SET LR1 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR5 CR0 ; SET LR6 LR7 ; SET LR9 CR0 ;;
    SET LR13 CR0 ;;
row:
    SET LR2 LR5 ; SET LR11 {{ cr.out0_d2 }} ;;
chunk:
    SET LR3 LR15 ; SET LR4 CR0 ;;
    BLT.S LR11 LR15 partial ;;
    B gather ;;
partial:
    SET LR3 LR11 ;;
gather:
    DEC LR4 1 ; SUB LR2 LR2 {{ cr.channel_step }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.channel_step }} ; DEC LR3 1 ;;
    BEQ LR3 CR0 gather_last ;;
gather_loop:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR4 1 ; DEC LR3 1 ; ADD LR2 LR2 {{ cr.channel_step }} ; BNE LR3 CR1 gather_loop ;;
gather_last:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR2 LR2 {{ cr.channel_step }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    BLT.S LR11 LR15 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SUB LR11 LR11 LR15 ;;
    INC LR1 1 ;;
    BNE LR11 CR0 chunk ;;
    B next_row ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
next_row:
    INC LR6 4 ; INC LR13 4 ; INC LR9 1 ;;
    BLT.S LR13 {{ cr.group_width }} not_group ;;
    SET LR13 CR0 ; SET LR6 LR7 ;;
    INC LR5 {{ ((in0_d3 * ((in0_d1 + 15) // 16) + 511) // 512) * 4 - ((in0_d3 * ((in0_d1 + 15) // 16) - 1) // 128) }} ;;
    B row_check ;;
not_group:
    BLT.S LR6 LR15 row_check ;;
    SUB LR6 LR6 LR15 ; INC LR5 1 ;;
row_check:
    BLT.S LR9 {{ cr.out0_d1 }} row ;;
    INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d0 }} batch ;;
    HALT ;;
