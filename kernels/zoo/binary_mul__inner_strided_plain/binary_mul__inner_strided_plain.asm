{% set nrows = out0_d0 * out0_d1 * out0_d2 %}
{% set width = out0_d3 %}
{% if in0_d2 == 2 * numel and width == 32 %}
{% macro short_row(start, label) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR6 {{ start }} ;;
{{ label }}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    INC LR6 2 ; INC LR7 1 ; ADDBI LRD8 1 ;;
    ADDBI LRD10 1 ; BLT.S LR7 {{ cr.lastlane }} {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
{% if nrows // 2 %}
pair:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    {{ short_row(1, 'first_lane') }}
    {{ short_row(65, 'second_lane') }}
    INC LR3 1 ; BLT.S LR3 LR12 pair ;;
{% endif %}
{% if nrows % 2 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    {{ short_row(1, 'last_lane') }}
{% endif %}
    HALT ;;
{% elif width == 128 and nrows <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for row in range(nrows) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if not loop.last %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    HALT ;;
{% else %}
{% set per = 128 // width %}
{% macro group(count) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR5 CR0 ; INC LR1 1 ;;
{% for row in range(count) %}
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if not loop.last %}; INC LR5 {{ width }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% if nrows // per > 0 %}
group_loop:
    {{ group(per) }}
    INC LR4 1 ; BLT.S LR4 LR12 group_loop ;;
{% endif %}
{% if nrows % per %}
    {{ group(nrows % per) }}
{% endif %}
    HALT ;;
{% endif %}
