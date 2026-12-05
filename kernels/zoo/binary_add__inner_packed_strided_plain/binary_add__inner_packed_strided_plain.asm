    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; INC LR13 128 ;;
batch:
    SET LR5 LR4 ; SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 CR0 ;;
chunk:
    SET LR11 CR0 ; SET LR12 LR13 ;;
    DEC LR12 1 ;;
gather:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.scalar }}.L ; ADD LR8 LR8 {{ cr.step_rows }} ;;
    ADD LR9 LR9 {{ cr.step_lanes }} ;;
    BLT.S LR9 LR13 nowrap ;;
    DEC LR9 128 ; INC LR8 1 ;;
nowrap:
    INC LR11 1 ; BLT.S LR11 LR12 gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR12 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR1 1 ; INC LR2 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} chunk ;;
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 LR13 row_ready ;;
    SET LR6 CR0 ; INC LR5 1 ;;
row_ready:
    BLT.S LR7 {{ cr.cols }} row ;;
{% if (out0_d1 % 256) != 0 %}
    SET LR12 CR0 ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR12 1 ;;
    BLT.S LR12 LR15 pad ;;
{% endif %}
    INC LR1 {{ (((in1_d1 + 15) // 16) * 16 - in1_d1) * in1_d2 // 128 }} ; ADD LR4 LR4 LR14 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
