{# Traverse the heads view in output order, collecting each packed row. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ;;
    SET LR9 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
head:
    SET LR1 LR9 ; SET LR5 CR0 ;;
    ADD LR1 LR1 LR10 ;;
group:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
pixel:
    SET LR3 LR11 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
element:
    MULT.EE LR3 {{ cr.scale_hi }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    MULT.EE LR3 {{ cr.scale_lo }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ;;
    INC LR3 1 ; INC LR4 1 ; INC LR7 1 ; BNE LR4 {{ cr.lanes }}.H not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR14 1 ; SET LR4 CR0 ;;
not_full:
    BEQ LR7 {{ cr.width }} pixel_done ;;
    BNE LR3 {{ cr.lanes }}.L element ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B element ;;
pixel_done:
    {# Reconstruct the next pixel's first input row. #}
    SET LR1 LR9 ;;
    ADD LR1 LR1 LR10 ;;
    {# LR15 counts the physical input rows already advanced in this head. #}
    ADD LR1 LR1 LR15 ; ADD LR15 LR15 {{ cr.chunks }} ;;
    ADD LR1 LR1 {{ cr.chunks }} ;;
    INC LR5 1 ; INC LR6 1 ;;
    BEQ LR5 {{ cr.pixels }} group_done ;;
    SET LR13 CR0 ;;
    INC LR13 9 ;;
    BLT.S LR6 LR13 pixel ;;
group_done:
    BEQ LR4 CR0 pad_rows ;;
    BEQ LR5 {{ cr.pixels }} last_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR14 1 ; B pad_rows ;;
last_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR14 1 ;;
pad_rows:
    SET LR13 CR0 ;;
    INC LR13 {{ ((out0_d3 * 9 + 255) // 256) * 2 }} ;;
    BEQ LR14 LR13 group_next ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR14 1 ; B pad_rows ;;
group_next:
    BLT.S LR5 {{ cr.pixels }} group ;;
    ADD LR11 LR11 {{ cr.width }} ; INC LR12 1 ;;
normalize_head:
    BLT.S LR11 {{ cr.lanes }}.L next_head ;;
    SUB LR11 LR11 {{ cr.lanes }}.L ; INC LR10 1 ; B normalize_head ;;
next_head:
    SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ out0_d1 }} ;;
    BLT.S LR12 LR13 head ;;
    ADD LR9 LR9 {{ cr.batch_rows }} ; INC LR8 1 ; SET LR13 CR0 ;;
    INC LR13 {{ out0_d0 }} ;;
    BLT.S LR8 LR13 batch ;;
    HALT ;;
