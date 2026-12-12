{# Two adjacent packed key groups occupy the low halves of two cyclic
   slots. A window starting at lane 64 puts the second group in the high
   output half. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR1 128 ; INC LR2 64 ;;
head:
    SET LR7 CR0 ; SET LR8 LR3 ;;
row:
    SET LR9 LR5 ; SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
tile:
    SET LR11 {{ cr.k }} ; SET LR12 LR9 ; SET LR13 LR4 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
    INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR1 ;;
    DEC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR2 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
inner:
    ADD LR12 LR12 {{ cr.bgap }} ; INC LR13 1 ;;
    BNE LR13 {{ cr.limit }} load_b ;;
    SET LR13 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
load_b:
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
    INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR1 ;;
    DEC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BNE LR11 CR1 inner ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
    SET LR8 LR3 ; ADD LR3 LR3 {{ cr.arows }} ; INC LR7 1 ;;
    SET LR8 LR3 ; BLT.S LR7 {{ cr.m }} row ;;
    INC LR15 1 ;;
    BEQ LR15 {{ cr.b }} done ;;
    ADD LR5 LR5 {{ cr.headstep }} ; ADD LR4 LR4 {{ cr.k }} ;;
    SET LR3 LR14 ;;
    BLT.S LR4 {{ cr.limit }} normalized ;;
    DEC LR4 128 ; INC LR3 1 ;;
normalize:
    BLT.S LR4 {{ cr.limit }} normalized ;;
    DEC LR4 128 ; INC LR3 1 ; B normalize ;;
normalized:
    SET LR14 LR3 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; INC LR9 2 ;;
    SET LR8 LR3 ; LD.MULT R0 LR8 {{ cr.in0 }} ; B tile ;;
done:
    HALT ;;
