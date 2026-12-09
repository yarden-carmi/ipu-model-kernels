    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 64 ;;
row:
    SET LR9 LR4 ; SET LR10 CR0 ;;
divide:
    BLT.S LR9 LR13 divided ;;
    DEC LR9 128 ; INC LR10 1 ; B divide ;;
divided:
    SET LR3 LR1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    SET LR12 {{ cr.outwidth }}.L ;;
gather:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ;;
    ADD LR10 LR10 {{ cr.linear_step }}.L ; ADD LR9 LR9 {{ cr.linear_step }}.H ; DEC LR12 1 ;;
    INC LR11 1 ; BLT.S LR9 LR13 normalized ;;
    DEC LR9 128 ; INC LR10 1 ;;
normalized:
    INC LR2 1 ;;
    BLT.S LR2 LR13 nostore ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
    INC LR3 1 ; SET LR11 LR13 ;;
nostore:
    BNE LR12 CR0 gather ;;
    BEQ LR2 CR0 next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next:
    INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 LR14 no_wrap ;;
    SET LR6 CR0 ; INC LR5 1 ;;
no_wrap:
    BLT.S LR4 {{ cr.dims }}.H row ;;
    HALT ;;
