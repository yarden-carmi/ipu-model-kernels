{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
{% endfor %}
    SET LR14 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
    INC LR15 127 ; DEC LR3 1 ;;
batch:
    SET LR2 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR6 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
width:
    ADD LR4 LR1 LR10 ; SET LR7 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ic }} ; INC LR7 1 ;;
    ADDBI LRD12 1 ; INC LR6 1 ; BLT.S LR6 LR15 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
not_full:
    BGE.S LR7 {{ cr.height }} width_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; B gather ;;
width_done:
    INC LR2 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 width_check ;;
    INC LR10 1 ;;
width_check:
    BLT.S LR2 {{ cr.width_count }} width ;;
    BEQ LR6 CR0 plane_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.plane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
plane_done:
    ADD LR1 LR1 {{ lr.channels }} ; DEC LR0 1 ;;
    BNE LR0 CR0 batch ;;
    HALT ;;
