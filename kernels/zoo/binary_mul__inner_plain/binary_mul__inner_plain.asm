{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro number(reg, n) %}
{% if n > 255 %}
    {{ number(reg, n // 2) }}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% if n % 2 %}INC {{ reg }} 1 ;;{% endif %}
{% else %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ n }} ;;
{% endif %}
{% endmacro %}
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
    {% if in0_d2 == 197 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR15 CR0 ;;
width:
    SET LR5 CR0 ; SET LR12 LR13 ;;
channel:
    ADD LR7 LR12 LR15 ; SET LR6 CR0 ;;
tile:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR0 CR0 ;;
    {{ number('LR9', in0_d2) }}
    {{ number('LR1', 128) }}
gather:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR8 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 7 ; ADD LR7 LR7 {{ cr.stream_end }} ; INC LR6 1 ;;
    INC LR0 1 ; ADDBI LRD10 1 ;;
    BEQ LR6 LR9 final_tile ;;
    BLT.S LR0 LR1 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_count }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {{ number('LR1', in0_d2 * ((in0_d3 + 127) // 128)) }}
    ADD LR12 LR12 LR1 ; INC LR5 1 ;;
    {{ number('LR1', in0_d1) }}
    BLT.S LR5 LR1 channel ;;
    INC LR4 1 ; INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 width_continue ;;
    INC LR15 1 ;;
width_continue:
    {{ number('LR1', in0_d3) }}
    BLT.S LR4 LR1 width ;;
    {{ number('LR1', in0_d1 * in0_d2 * ((in0_d3 + 127) // 128)) }}
    ADD LR13 LR13 LR1 ; INC LR3 1 ;;
    {{ number('LR1', in0_d0) }}
    BLT.S LR3 LR1 batch ;;
    HALT ;;
