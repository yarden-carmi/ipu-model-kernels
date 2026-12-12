{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(c, acc) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% if in0_d2 == 120 or in0_d2 == 240 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.scale_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.scale_nx, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    {% if in0_d2 == 197 or in0_d2 == 1 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    {% if in0_d3 % 128 == 0 or in0_d3 <= 128 %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    {% if in0_d0 * in0_d1 * in0_d2 * ((in0_d3 + 127) // 128) > 1 %}
stream:
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{% if in0_d3 <= 128 %}L{% else %}H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR2 LR15 stream ;;
    {% endif %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{% if in0_d3 <= 128 %}L{% else %}H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
    {% else %}
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% if in0_d3 % 128 and in0_d3 > 128 %}
    INC LR3 1 ; BEQ LR3 {{ cr.stream_end }} tail ;;
    {% endif %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{% if in0_d3 <= 128 %}L{% else %}H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
    {% if in0_d3 % 128 and in0_d3 > 128 %}
tail:
    SET LR3 CR0 ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
    {% endif %}
    {% endif %}
