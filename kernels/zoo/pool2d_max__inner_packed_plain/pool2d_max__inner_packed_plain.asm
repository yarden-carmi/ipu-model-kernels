{% macro pixel(last, y, x) %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; INC LR7 2 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 2 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR5 2 ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR6 2{% if last %} ; INC LR8 1 ; BLT.S LR8 LR9 segment_{{ y }}_{{ x }}{% endif %} ;;
{% endmacro %}
{% macro segment(y, x, n) %}
{% set a = y * 2 * in0_d3 + 2 * x %}
{% set b = a + in0_d3 %}
    SET LR1 LR12 ; SET LR2 LR12 ; SET LR4 CR0 ;;
    INC LR1 {{ a // 128 }} ; INC LR2 {{ b // 128 }} ; INC LR4 {{ a % 128 }} ;;
    SET LR5 LR4 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR5 1 ; INC LR6 {{ 128 + b % 128 }} ; INC LR7 {{ 127 + b % 128 }} ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR9 {{ n // 2 - 1 }} ;;
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
segment_{{ y }}_{{ x }}:
{{ pixel(false, y, x) }}
{{ pixel(true, y, x) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
group:
{% for y in range(2) %}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for x in range(0, out0_d3, 4) %}
{% set a = y * 2 * in0_d3 + 2 * x %}
{% set b = a + in0_d3 %}
{% set wide = x % 8 == 0 and x + 8 <= out0_d3 and a % 128 <= 112 and b % 128 <= 112 %}
{% set prev_a = a - 8 %}
{% set prev_b = b - 8 %}
{% set skipped = x % 8 == 4 and prev_a % 128 <= 112 and prev_b % 128 <= 112 %}
{% if not skipped %}{{ segment(y, x, 8 if wide else 4) }}{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% endfor %}
    ADD LR12 LR12 {{ cr.group_rows }} ;;
    BLT.S LR10 {{ cr.rows }} group ;;
    HALT ;;
