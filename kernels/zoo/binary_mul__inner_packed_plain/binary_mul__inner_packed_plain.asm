{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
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
    LD.MULT R0 LR14 {{ cr.scalar }} ; SET LR0 CR1 ;;
plane:
    SET LR2 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; BEQ {{ cr.plane_rows }} CR1 last_row ;;
row:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; INC LR1 1 ; INC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR15 row ;;
last_row:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
    INC LR0 1 ; BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
