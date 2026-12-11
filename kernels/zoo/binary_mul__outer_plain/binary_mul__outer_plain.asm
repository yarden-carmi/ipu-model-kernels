{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set coeff = 'CR1' if in0_d3 == 1500 else cr.oc %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR5 1 ;;
    LD.LUT 0 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 1 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 2 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 3 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 4 CR0 LR5 ; INC LR5 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
{% if in0_d3 == 80 %}
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
{% else %}
    {{ product(cr.ic, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.oc, 'ADD') }}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ; SET LR0 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
batch:
    SET LR9 CR0 ; SET LR10 LR8 ;;
channel:
    SET LR11 CR0 ;;
chunk:
    ADD LR1 LR10 LR11 ; SET LR2 CR1 ; ADD LR13 LR11 CR1 ;;
    SUB LR1 LR1 LR7 ;;
    BEQ LR13 {{ cr.plane_rows }} tail_setup ;;
    ADD LR13 LR3 LR11 ;;
    SUB LR13 LR13 {{ cr.plane_rows }} ;;
row:
    LD.MULT R0 LR13 {{ cr.in0 }} ; ADD LR13 LR13 {{ cr.plane_rows }} ;;
    MULT.VE LR14 {{ coeff }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR1 LR1 LR7 ; INC LR2 1 ; BLT.S LR2 {{ cr.h }} row ;;
    BEQ CR0 CR0 chunk_done ;;
tail_setup:
    ADD LR13 LR3 LR11 ;;
    SUB LR13 LR13 {{ cr.plane_rows }} ;;
tail_row:
    LD.MULT R0 LR13 {{ cr.in0 }} ; ADD LR13 LR13 {{ cr.plane_rows }} ;;
    MULT.VE LR14 {{ coeff }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR1 LR1 LR7 ; INC LR2 1 ; BLT.S LR2 {{ cr.h }} tail_row ;;
chunk_done:
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.plane_rows }} chunk ;;
    ADD LR10 LR10 {{ cr.plane_rows }} ; ADD LR3 LR3 LR15 ; INC LR9 1 ;;
    BLT.S LR9 LR6 channel ;;
    ADD LR8 LR8 LR12 ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} batch ;;
    HALT ;;
