{% set full = cr.outds ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
width:
    SET LR7 CR0 ; SET LR8 LR3 ;;
channel:
    ADD LR9 LR8 LR5 ; SET LR11 CR0 ;;
chunk:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
gather:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR9 LR9 {{ cr.ic }} ; INC LR11 1 ;;
    ADDBI LRD12 1 ; DEC LR14 1 ; BLT.S LR11 {{ cr.h }} gather_check ;;
    B gathered ;;
gather_check:
    BNE LR14 CR0 gather ;;
gathered:
    BEQ LR11 {{ cr.h }} last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B chunk ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; ADD LR8 LR8 {{ cr.plane }} ; INC LR7 1 ;;
    BLT.S LR7 LR10 channel ;;
    INC LR4 1 ; INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 same_width_chunk ;;
    INC LR5 1 ;;
same_width_chunk:
    BLT.S LR4 {{ cr.w }} width ;;
    SET LR7 CR0 ;;
next_plane:
    ADD LR3 LR3 {{ cr.plane }} ; INC LR7 1 ;;
    BLT.S LR7 LR10 next_plane ;;
    INC LR2 1 ;;
    BLT.S LR2 LR15 batch ;;
    HALT ;;
