{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR5 1 ; SET LR3 CR0 ;;
    LD.LUT 0 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 1 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 2 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 3 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 4 CR0 LR5 ; INC LR5 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
{% if in0_d3 <= 128 and in0_d0 * in0_d1 * in0_d2 >= 2 %}
    SET LR1 CR0 ; SET LR2 CR0 ; DEC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ;;
stream:
{% if in0_d3 == 32 %}
    MULT.RC.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
{% else %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
{% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ; BLT.S LR2 LR15 stream ;;
{% if in0_d3 == 32 %}
    MULT.RC.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
{% else %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
{% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
{% else %}
plane:
    SET LR2 CR0 ;;
row:
    SET LR7 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ;;
{% if in0_d3 == 32 %}
    MULT.RC.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ;;
{% else %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ;;
{% endif %}
    BEQ LR7 {{ cr.ic }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR1 1 ; INC LR3 1 ; BLT.S LR7 {{ cr.ic }} chunk ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.h }} row ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
