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
    INC LR0 1 ;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    {% if in0_d3 >= 128 %}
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
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% if in0_d3 < 128 %}
channel:
    SET LR4 CR0 ;;
group:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.pack_count }} ; INC LR4 1 ;;
    {% if in0_d2 % (128 // in0_d3) %}
    {{ number('LR9', (in0_d2 + (128 // in0_d3) - 1) // (128 // in0_d3)) }}
    BNE LR4 LR9 rows ;;
    {{ number('LR6', in0_d2 % (128 // in0_d3)) }}
    {% endif %}
rows:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
    {{ number('LR8', in0_d3 - 1) }}
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ; INC LR7 1 ;;
    {% if in0_d3 > 1 and in0_d3 <= 32 %}
    {% for i in range(in0_d3 - 1) %}
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ; ADDBI LRD12 1 ; ADDBI LRD10 1 ; INC LR7 1 ;;
    {% endfor %}
    {% elif in0_d3 > 1 %}
lane:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ; ADDBI LRD12 1 ; ADDBI LRD10 1 ; INC LR7 1 ; BLT.S LR7 LR8 lane ;;
    {% endif %}
    ADDBI LRD10 1 ;;
    INC LR5 1 ;;
    BLT.S LR5 LR6 rows ;;
    {% if in0_d2 % (128 // in0_d3) %}
    BEQ LR4 LR9 laststore ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B stored ;;
laststore:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
stored:
    {{ number('LR9', (in0_d2 + (128 // in0_d3) - 1) // (128 // in0_d3)) }}
    BLT.S LR4 LR9 group ;;
    INC LR3 1 ;;
    {{ number('LR9', in0_d0 * in0_d1) }}
    BLT.S LR3 LR9 channel ;;
{% else %}
    {% if in0_d3 % 128 == 0 and in0_d0 == 1 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
stream:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ cr.stream_end }} stream ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% else %}
    {{ number('LR4', in0_d0 * in0_d1 * in0_d2) }}
row:
    SET LR5 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ;;
    INC LR1 1 ;;
    {{ number('LR6', (in0_d3 + 127) // 128) }}
    BEQ LR5 LR6 lastchunk ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B chunk ;;
lastchunk:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 LR4 row ;;
    {% endif %}
{% endif %}
    HALT ;;
