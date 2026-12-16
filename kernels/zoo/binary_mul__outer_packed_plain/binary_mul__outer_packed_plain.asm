    DEC LR8 1 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
iloop:
    LD.MULT R0 LR14 {{ cr.in0 }} ; SET LR4 CR0 ; SET LR9 CR0 ;;
gloop:
    INC LR8 1 ; SET LR10 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR5 ;;
tloop:
    MULT.RC.VE LR5 LR7 0 LR15 {{ cr.all }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR5 ; INC LR4 1 ;;
    ADDBI LRD2 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.c127 }} tloop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.all }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR9 1 ; BLT.S LR9 {{ cr.gm1 }} gloop ;;
    INC LR14 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.icm1 }} iloop ;;
    HALT ;;
