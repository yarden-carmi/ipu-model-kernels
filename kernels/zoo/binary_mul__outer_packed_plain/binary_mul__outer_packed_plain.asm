{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro prod(c, a) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ a }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ prod('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    BEQ {{ cr.qf_in0 }}.L LR8 scalar_ready ;;
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ prod(cr.fp_top, 'ADD.FIRST') }}
    {{ prod(cr.fp_base, 'SUB') }}
    {{ prod(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
scalar_ready:
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    SET LR3 CR0 ; SET LR4 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; BEQ LR7 CR1 single ;;
    DEC LR3 1 ;;
stream:
    MULT.RC.VE LR14 LR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR14 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; BLT.S LR4 LR6 stream ;;
final:
    MULT.RC.VE LR14 LR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
single:
    MULT.RC.VE LR14 LR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
