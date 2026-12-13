{# Packed input rows are contiguous within each 256-item group. #}
{% if in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
aligned_batch:
    SET LR1 LR3 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
aligned_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{cr.rowcount}} aligned_rows ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    ADD LR3 LR3 {{cr.batchstride}} ; INC LR4 1 ; BLT.S LR4 {{cr.batches}} aligned_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; DEC LR2 1 ;;
batch:
    SET LR6 LR3 ; SET LR7 CR0 ; SET LR8 CR0 ;;
row:
    SET LR9 LR6 ; SET LR10 CR0 ;;
{% if in0_d2 > 128 %}
chunk:
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
    INC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR11 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{cr.tiles}} chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
    INC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR11 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    INC LR6 {{in0_d2 // 128}} ; INC LR8 {{in0_d2 % 128}} ; INC LR7 1 ;;
    BLT.S LR8 LR11 no_carry ;;
    DEC LR8 128 ; INC LR6 1 ;;
no_carry:
    BLT.S LR7 {{cr.spatial}} row ;;
    ADD LR3 LR3 {{cr.batchstride}} ; INC LR4 1 ; BLT.S LR4 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
