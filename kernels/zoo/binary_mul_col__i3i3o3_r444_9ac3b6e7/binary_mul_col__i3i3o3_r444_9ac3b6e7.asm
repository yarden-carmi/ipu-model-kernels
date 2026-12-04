    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
channel:
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR7 CR1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD2 7 ;;
pixel:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD2 7 ; ADDBI LRD2 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.width_end }} pixel ;;
    INC LR5 1 ; INC LR6 1 ; ADDBI LRD2 1 ;;
    BEQ LR5 {{ cr.inner }} last_group ;;
    BLT.S LR6 {{ cr.pack }} channel ;;
    ADDBI LRD2 -1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD2 7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B row ;;
last_group:
    ADDBI LRD2 -1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.last_valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD2 7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR5 CR0 ;;
    BLT.S LR4 {{ cr.rows }} row ;;
    HALT ;;
