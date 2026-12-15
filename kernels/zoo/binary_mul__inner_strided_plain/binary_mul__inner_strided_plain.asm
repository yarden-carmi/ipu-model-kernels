    SET LR10 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ; DEC LR8 1 ;;
batch:
    SET LR4 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
channel:
    LD.MULT.CYCLIC LR4 {{ cr.c0 }} LR10 ; SET LR11 CR0 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR4 {{ cr.c2 }} LR11 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR9 CR0 ;;
    INC LR12 128 ; LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR12 ;;
    ADD LR6 LR13 LR15 ;;
    SUB LR6 LR6 {{ cr.blocks }} ;;
tile:
    SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.blocks }} ;;
    DEC LR7 1 ;;
pixel:
    MULT.RC.VE LR10 LR3 0 LR10 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.masks }}.L ; INC LR7 1 ;;
    MULT.RC.VE LR11 LR3 0 LR10 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.masks }}.L ; BEQ LR7 {{ cr.limits }}.L last_pixel ;;
    MULT.RC.VE LR12 CR1 0 LR10 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR7 {{ cr.masks }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.blocks }} ; B pixel ;;
last_pixel:
    MULT.RC.VE LR12 CR1 0 LR10 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR7 {{ cr.masks }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.limits }}.H tile ;;
    INC LR4 1 ; INC LR3 1 ; BEQ LR3 {{ cr.limits }}.L wrap ;;
next_channel:
    BLT.S LR4 {{ cr.dims }}.L channel ;;
    ADD LR13 LR13 {{ cr.batch_rows }} ; INC LR5 1 ; BLT.S LR5 {{ cr.dims }}.H batch ;;
    HALT ;;
wrap:
    SET LR3 CR0 ; INC LR15 1 ; B next_channel ;;
