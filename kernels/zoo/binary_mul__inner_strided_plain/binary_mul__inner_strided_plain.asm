    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR3 CR0 ;;
element:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD6 7 ; INC LR3 1 ;;
    ADDBI LRD6 1 ; ADD LR4 LR4 {{ cr.step }} ;;
    BLT.S LR4 LR10 no_wrap ;;
    DEC LR4 128 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
no_wrap:
    BLT.S LR3 {{ cr.zcnt }} element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.heads }} head ;;
    HALT ;;
