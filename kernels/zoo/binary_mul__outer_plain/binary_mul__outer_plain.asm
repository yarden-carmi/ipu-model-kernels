{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
{% if not const %}
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
{% endif %}
{% if in0_d2 <= 128 %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * in0_d3 > 1 %}
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; BLT.S LR2 {{ lr.lastrow }} stream ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% else %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
plane:
    SET LR5 CR0 ;;
chunk:
    SET LR6 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    BEQ LR5 {{ lr.lastchunk }} lastrow ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next ;;
lastrow:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
    INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ lr.width }} row ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ lr.nchunks }} chunk ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
