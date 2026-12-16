{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% if const %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR6 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    MULT.VE LR14 {{ cr.fp_hi }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_lo }} 0 LR14 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
{% else %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR6 CR0 ;;
    LD.MULT R0 LR14 {{ cr.fp_lo }} ;;
{% endif %}
    SET LR15 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; SET LR6 CR0 ;;
d0loop:
    SET LR4 CR0 ; SET LR7 LR6 ;;
d1loop:
    SET LR5 CR0 ; SET LR1 LR7 ;;
d3loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{ cr.h }} ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.plane_rows }} d3loop ;;
    INC LR4 1 ; INC LR7 1 ;;
    BLT.S LR4 {{ cr.h }} d1loop ;;
    ADD LR6 LR6 {{ cr.s0 }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.planes }} d0loop ;;
    HALT ;;
