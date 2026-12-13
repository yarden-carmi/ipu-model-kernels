{% set full = cr.ds_full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coefficient }} LR0 ;;
batch:
    SET LR3 CR0 ; SET LR10 LR1 ; SET LR14 LR1 ;;
head:
    SET LR11 CR0 ; SET LR12 CR0 ;;
row:
    SET LR4 LR10 ; SET LR13 CR0 ;;
tile:
    SET LR8 CR0 ; INC LR13 1 ;;
    DEC LR8 1 ;;
    SET LR5 LR15 ; BEQ LR13 {{ cr.oc }} start ;;
    SET LR5 CR0 ; INC LR5 128 ;;
start:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    BEQ LR5 CR1 final ;;
    DEC LR5 1 ;;
gather:
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR8 {{ cr.ds_full }}.H ; INC LR8 1 ; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR5 1 ; BNE LR5 CR1 gather ;;
final:
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR8 {{ cr.ds_full }}.H ; INC LR8 1 ; ADD LR4 LR4 {{ cr.ic }} ;;
    BEQ LR13 {{ cr.oc }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_output }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR12 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR12 {{ cr.out0_d2 }} row ;;
    ADD LR14 LR14 {{ cr.head_stride }} ;;
    SET LR10 LR14 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 {{ cr.batch_stride }} ;;
    BLT.S LR1 {{ cr.batch_end2 }} batch ;;
    HALT ;;
