{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR3 CR0 ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    MULT.VE LR14 {{ cr.fp_hi }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_lo }} 0 LR14 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
plane:
    SET LR2 CR0 ; SET LR10 LR1 ; SET LR11 CR0 ;;
width:
    SET LR4 LR10 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.input_chunks }} ; INC LR6 1 ; INC LR5 1 ;;
    ADDBI LRD12 1 ; BEQ LR5 {{ cr.in0_d2 }} last ;;
    BLT.S LR6 LR9 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR10 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.in0_d3 }} width ;;
    ADD LR1 LR1 {{ cr.input_plane }} ; INC LR0 1 ;;
    BLT.S LR0 LR15 plane ;;
    HALT ;;
