    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR10 CR0 ; DEC LR1 1 ;;
    INC LR10 128 ;;
head:
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR9 LR11 ;;
token:
    SET LR0 LR9 ; SET LR4 LR12 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR3 CR0 ;;
element:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD6 7 ; INC LR3 1 ;;
    ADDBI LRD6 1 ; ADD LR4 LR4 {{ cr.step }} ;;
    BLT.S LR4 LR10 no_wrap ;;
    DEC LR4 128 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
no_wrap:
    BLT.S LR3 {{ cr.zcnt }} element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR13 1 ; INC LR14 1 ;;
    ADD LR9 LR9 {{ cr.chunks }} ; BLT.S LR14 {{ cr.tokens }} token ;;
    ADD LR12 LR12 {{ cr.head_step }} ; INC LR2 1 ;;
head_wrap:
    BLT.S LR12 LR10 head_next ;;
    DEC LR12 128 ; INC LR11 1 ; B head_wrap ;;
head_next:
    BLT.S LR2 LR15 head ;;
    HALT ;;
