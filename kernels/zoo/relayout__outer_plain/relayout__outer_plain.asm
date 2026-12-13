    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 126 ;;
batch:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR10 LR11 ; SET LR12 CR0 ;;
row:
    ADD LR3 LR10 LR4 ; SET LR7 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% if in0_d3 // 128 %}
chunk:
    SET LR5 CR0 ;;
    DEC LR5 1 ; INC LR7 1 ;;
pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.full}}.H ; ADD LR3 LR3 {{cr.blocks}} ; INC LR5 1 ; BLT.S LR5 LR13 pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; BLT.S LR7 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d3 % 128 %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
tail_pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.full}}.H ; ADD LR3 LR3 {{cr.blocks}} ; INC LR5 1 ; BLT.S LR5 {{lr.tailcount}} tail_pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR10 LR10 {{cr.rowstride}} ; INC LR12 1 ; BLT.S LR12 {{cr.height}} row ;;
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 {{cr.lanes}} lane_ok ;;
    SET LR6 CR0 ; INC LR4 1 ;;
lane_ok:
    BLT.S LR9 {{cr.channels}} channel ;;
    ADD LR11 LR11 {{cr.batchstride}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
