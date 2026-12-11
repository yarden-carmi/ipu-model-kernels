// Gather one output row from the two differently ordered inputs.
// LR9:LR10 is the start of the current input0 logical row;
// LR11:LR12 is the corresponding input1 row and lane.
    SET LR13 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
batch:
    SET LR9 LR15 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    SET LR12 LR14 ;;
    INC LR12 128 ;;
height:
    SET LR1 LR9 ; SET LR2 LR10 ; SET LR3 LR11 ;;
    SET LR5 LR12 ; SET LR8 CR0 ; SET LR6 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR8 1 ;;
    LD.MULT R1 LR3 {{ cr.in1 }} ; MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.step }}.L ; ADD LR2 LR2 {{ cr.step }}.H ; ADD LR3 LR3 {{ cr.colstep }} ;;
    INC LR6 1 ; BLT.S LR2 {{ cr.one }}.H no_carry ;;
    DEC LR2 128 ; INC LR1 1 ;;
no_carry:
    BEQ LR8 {{ cr.sizes }}.H last_row ;;
    BLT.S LR6 {{ cr.one }}.H channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR6 CR0 ;;
    INC LR4 1 ; B channel ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    INC LR10 1 ; INC LR12 1 ; INC LR7 1 ;;
    BLT.S LR10 {{ cr.one }}.H base_ok ;;
    SET LR10 CR0 ; INC LR9 1 ;;
base_ok:
    SET LR6 LR12 ;;
    SUB LR6 LR6 LR14 ;;
    DEC LR6 64 ;;
    BLT.S LR6 {{ cr.one }}.H in1_ok ;;
    SET LR12 LR14 ; ADD LR11 LR11 {{ cr.reset }}.H ;;
    INC LR12 128 ;;
in1_ok:
    BLT.S LR7 {{ cr.sizes }}.L height ;;
    SUB LR11 LR11 {{ cr.reset }}.L ; INC LR14 64 ;;
    BLT.S LR14 {{ cr.one }}.H batch_next ;;
    SET LR14 CR0 ; INC LR11 1 ;;
batch_next:
    ADD LR15 LR15 {{ cr.batchstep }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.width }}.H batch ;;
    HALT ;;
