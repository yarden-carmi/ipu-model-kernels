// Gather the transposed second input directly into the accumulator.
    INC LR11 128 ; SET LR10 CR0 ; SET LR1 CR0 ;;
batch:
    SET LR5 LR10 ; SET LR6 CR0 ; SET LR9 CR0 ;;
row:
    SET LR7 LR5 ; SET LR12 CR0 ;;
chunk:
    SET LR2 LR7 ; SET LR3 LR6 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; DEC LR4 1 ; INC LR12 1 ;;
{% if out0_d2 % 128 %}
    BEQ LR12 {{ cr.chunks }} short_gather ;;
    INC LR8 1 ;;
    B gather ;;
short_gather:
    INC LR8 {{ 129 - out0_d2 % 128 }} ;;
{% else %}
    INC LR8 1 ;;
{% endif %}
gather:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; INC LR4 1 ; ADD LR2 LR2 {{ cr.step }} ;;
    ADD LR3 LR3 {{ cr.rem }} ; BLT.S LR3 {{ cr.threshold }} no_carry ;;
    DEC LR3 128 ; INC LR2 1 ;;
no_carry:
    INC LR8 1 ; BLT.S LR8 LR11 gather ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    SET LR8 LR1 ;;
    BEQ LR12 {{ cr.chunks }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; ADD LR7 LR7 LR14 ; B chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR6 1 ; INC LR9 1 ;;
    BLT.S LR6 LR11 row_next ;;
    SET LR6 CR0 ; INC LR5 1 ;;
row_next:
    BLT.S LR9 LR14 row ;;
    ADD LR10 LR10 {{ cr.batchstep }} ; INC LR13 1 ;;
    BLT.S LR13 LR15 batch ;;
    HALT ;;
