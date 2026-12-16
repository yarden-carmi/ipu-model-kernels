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
{% macro group(valid, tag) %}
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {% for slot in range(4) %}
    {% if slot < valid %}
    SET LR7 LR12 ; SET LR5 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {% else %}
    SET LR7 LR12 ; SET LR5 CR0 ;;
    {% endif %}
    {% if slot %}INC LR8 1 ;;{% endif %}
{{tag}}_channel_{{slot}}:
    {% if slot < valid %}
    MULT.RC.VE LR14 LR8 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 7 ; ADD LR7 LR7 LR15 ; INC LR6 1 ; INC LR5 1 ;;
    ADDBI LRD10 1 ; BNE LR6 LR1 {{tag}}_notfull_{{slot}} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {% else %}
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 7 ; INC LR6 1 ; INC LR5 1 ;;
    ADDBI LRD10 1 ; BNE LR6 LR1 {{tag}}_notfull_{{slot}} ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
{{tag}}_notfull_{{slot}}:
    BLT.S LR5 LR0 {{tag}}_channel_{{slot}} ;;
    {% endfor %}
    {% if (in0_d1 * 4) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_count }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {% endif %}
{% endmacro %}
{% macro group4(tag) %}
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {% for slot in range(4) %}
    SET LR7 LR12 ; SET LR5 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {% if slot %}INC LR8 1 ;;{% endif %}
{{tag}}_blk_{{slot}}:
    {% for t in range(8) %}
    {% if t == 0 %}
    MULT.RC.VE LR14 LR8 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 7 ; ADD LR7 LR7 LR15 ; LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR6 8 ; INC LR5 8 ;;
    {% else %}
    MULT.RC.VE LR14 LR8 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 7 ; ADD LR7 LR7 LR15 ; LD.MULT R0 LR7 {{ cr.in0 }} ; ADDBI LRD10 1 ;;
    {% endif %}
    {% endfor %}
    ADDBI LRD10 1 ; BNE LR6 LR1 {{tag}}_blk_{{slot}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; BLT.S LR5 LR0 {{tag}}_blk_{{slot}} ;;
    {% endfor %}
    {% if (in0_d1 * 4) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_count }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    {% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% if in0_d3 >= 80 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.scale_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.scale_nx, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    {% if in0_d2 == 197 %}
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_neg, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    {{ number('LR0', in0_d1) }}
    {{ number('LR1', 128) }}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR4 CR0 ;;
height:
    SET LR12 LR13 ; SET LR9 CR0 ; SET LR8 CR0 ;;
    {% if in0_d3 // 4 %}
width:
    {% if in0_d1 % 128 == 0 %}{{ group4('full') }}{% else %}{{ group(4, 'full') }}{% endif %}
    INC LR9 1 ; INC LR8 1 ;;
    BNE LR8 LR1 width_next ;;
    SET LR8 CR0 ; INC LR12 1 ;;
width_next:
    {{ number('LR7', in0_d3 // 4) }}
    BLT.S LR9 LR7 width ;;
    {% endif %}
    {% if in0_d3 % 4 %}
    {{ group(in0_d3 % 4, 'tail') }}
    {% endif %}
    {{ number('LR7', (in0_d3 + 127) // 128) }}
    ADD LR13 LR13 LR7 ; INC LR4 1 ;;
    {{ number('LR7', in0_d2) }}
    BLT.S LR4 LR7 height ;;
    {{ number('LR7', (in0_d1 - 1) * in0_d2 * ((in0_d3 + 127) // 128)) }}
    ADD LR13 LR13 LR7 ; INC LR3 1 ;;
    {{ number('LR7', in0_d0) }}
    BLT.S LR3 LR7 batch ;;
    HALT ;;
