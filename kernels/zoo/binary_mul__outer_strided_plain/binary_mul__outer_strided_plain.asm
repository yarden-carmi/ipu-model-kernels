    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR13 CR0 ; SET LR15 {{ cr.out0_d3 }} ; DEC LR1 1 ;;
    DEC LR15 1 ;;
batch:
    SET LR10 CR0 ; SET LR12 LR13 ;;
head:
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
token:
    ADD LR2 LR12 LR14 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR3 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR8 CR1 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.stride }} ; INC LR8 1 ;;
    BGE.S LR8 {{ cr.out0_d3 }} last ;;
feature:
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.stride }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 LR15 feature ;;
last:
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR9 1 ; INC.MODP2 LR3 CR1 7 ;;
    BGE.S LR9 {{ cr.out0_d2 }} nexthead ;;
    BNZ LR3 token ;;
    INC LR14 1 ; B token ;;
nexthead:
    ADD LR12 LR12 {{ cr.headstride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d1 }} head ;;
    ADD LR13 LR13 {{ cr.batchstride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.out0_d0 }} batch ;;
    HALT ;;
