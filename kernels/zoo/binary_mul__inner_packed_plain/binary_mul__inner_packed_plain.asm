{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro coefficient(value, acc) %}
    MULT.VE LR0 {{ value }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row() %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR0 1 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    {{ coefficient('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    {{ coefficient(cr.fp_top, 'ADD.FIRST') }}
    {{ coefficient(cr.fp_base, 'SUB') }}
    {{ coefficient(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR1 {{ cr.last_row }} final ;;
stream:
    {{ row() }} ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }}
    ; BLT.S LR1 {{ cr.penultimate }} stream ;;
final:
    {{ row() }} ; INC LR2 1 ; HALT ;;
