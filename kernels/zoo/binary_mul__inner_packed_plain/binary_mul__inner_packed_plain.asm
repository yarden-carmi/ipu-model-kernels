{% set pack = 4 %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set chunks = (pack * in0_d3 + 127) // 128 %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR1 CR0 ;;
    SET LR9 CR0 ; SET LR2 CR0 ; DEC LR4 1 ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
batch:
    SET LR3 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {% for g in range(groups) %}
    {% for c in range(chunks) %}
    {% set valid = ([pack, in0_d2 - g * pack]|min) * in0_d3 - c * 128 %}
    {% if valid >= 128 %}{{ row(cr.full ~ '.L') }}
    {% elif valid > 0 %}{{ row(cr.regular ~ '.L' if g < groups - 1 else cr.tail ~ '.L') }}
    {% else %}{{ row(cr.tail ~ '.H') }}{% endif %}
    {% endfor %}
    {% endfor %}
    INC LR3 1 ; INC LR2 1 ;;
    BLT.S LR2 LR5 no_wrap ;;
    SET LR2 CR0 ; INC LR1 1 ;;
no_wrap:
    BLT.S LR3 {{ cr.inner }} channel ;;
    {% if inner % 128 %}
    SET LR2 CR0 ; INC LR1 1 ;;
    {% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.in0_d0 }} batch ;;
    HALT ;;
