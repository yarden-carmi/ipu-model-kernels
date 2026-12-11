{% set full = cr.widths ~ '.L' %}
{% set one = cr.widths ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set bq = cr.qf_in1 ~ '.L' %}
{% macro next_coeff() -%}
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.coeff }} LR0
{%- endmacro %}
{% macro coeff(src='CR1') -%}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ iq }}
{%- endmacro %}
{% macro spatial(width, extra='') %}
    INC LR2 1 ; MULT.RC.VE LR0 LR0 0 LR0 {{ width }} {{ bq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {{ extra }} ;;
{% endmacro %}
{% macro dot(first=false) %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {% for i in range(3) %}
        MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ iq }} ; AGG.SUM{{ '.FIRST' if first and loop.first else '' }} LR0 {{ full }} ; {{ next_coeff() }} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
        {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    {% endfor %}
    SET LR0 CR0 ; DEC LR2 1 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ;;
    {# Hardsigmoid is affine between its LUT endpoints, 0 at -3 and 1 at +3.
       Interpolate to avoid stepping the small gates near the lower endpoint. #}
    {{ coeff() }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ one }} {{ iq }} {{ cr.gate }} LR0 ;;
    INC LR7 1 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.coeff }} LR0 ;;
    {{ coeff('LR0') }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ one }} {{ iq }} {{ cr.gate }} LR7 ;;
    INC LR1 1 ; SET LR9 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR5 {{ cr.chunks }} ; {{ next_coeff() }} ;;
    {{ dot(true) }}
    {# Subsequent chunks retain the previous partial sum. #}
    {% if s0_k > 128 %}
    DEC LR5 1 ; INC LR3 1 ;;
    BEQ LR5 CR0 bias ;;
remaining:
    {{ dot() }}
    DEC LR5 1 ; INC LR3 1 ;;
    BNE LR5 CR0 remaining ;;
bias:
    {% endif %}
    {% for i in range(3) %}
        {{ coeff() }} ; AGG.SUM LR0 {{ one }} ; {% if loop.last %}LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0{% else %}{{ next_coeff() }}{% endif %} ;;
    {% endfor %}
    {{ coeff() }} ; AGG.SUM LR0 {{ one }} ; ACTIVATE.QUANTIZE relu6 {{ one }} {{ iq }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.gate }} ; SET LR6 LR2 ;;
    {{ coeff('LR0') }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ one }} {{ bq }} {{ cr.gate }} LR0 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ; SET LR4 CR0 ;;
    {% set prefetch = '; INC LR6 1 ; LD.MULT.CYCLIC LR6 ' ~ cr.in1 ~ ' LR0' %}
    {% set rows = (in1_d2 + (128 // in1_d3) - 1) // (128 // in1_d3) %}
    {% if rows <= 32 %}
        {% for i in range(rows) %}
            {{ spatial(cr.rowbounds ~ ('.H' if loop.last else '.L'), '; INC LR9 1 ; BLT.S LR9 ' ~ cr.lasts ~ '.L channel' if loop.last else prefetch) }}
        {% endfor %}
    {% else %}
plane:
        {{ spatial(cr.rowbounds ~ '.L', prefetch ~ '; INC LR4 1 ; BLT.S LR4 ' ~ cr.lasts ~ '.H plane') }}
        {{ spatial(cr.rowbounds ~ '.H', '; INC LR9 1 ; BLT.S LR9 ' ~ cr.lasts ~ '.L channel') }}
    {% endif %}
    HALT ;;
