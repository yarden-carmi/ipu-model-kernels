{% macro add_row(mask, count=none, label=none) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR5 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 {% if count %}; INC LR2 1 ; BLT.S LR2 {{ count }} {{ label }}{% endif %} ;;
{% endmacro %}
{% macro segment(n, count, mask, label, partial=false) %}
{% if n > 0 %}
{% if n > 1 %}    SET LR2 CR1 ;;
{% if partial %}    INC LR2 1 ;;
{% endif %}
{{ label }}:
{% endif %}
    {{ add_row(mask, count if n > 1 else none, label) }}
{% endif %}
{% endmacro %}
{% set regular_n = (out0_d3 * 4) // 128 %}
{% set last_len = out0_d3 * ((out0_d1 - 1) % 4 + 1) %}
{% set last_n = last_len // 128 %}
{% set zero_n = (out0_d3 * 4 + 127) // 128 - (last_len + 127) // 128 %}
outer:
{% if (out0_d1 + 3) // 4 > 1 %}
    SET LR3 CR0 ;;
groups:
    {{ segment(regular_n, cr.regular_rows, cr.full ~ '.L', 'regular_loop', (out0_d3 * 4) % 128 != 0) }}
{% if (out0_d3 * 4) % 128 %}    {{ add_row(cr.regular ~ '.L') }}{% endif %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} groups ;;
{% endif %}
    {{ segment(last_n, cr.last_rows, cr.full ~ '.L', 'last_loop', last_len % 128 != 0) }}
{% if last_len % 128 %}    {{ add_row(cr.tail ~ '.L') }}{% endif %}
{% if zero_n > 0 %}
{% if zero_n > 1 %}    SET LR2 {{ cr.last_rows }} ;;
    INC LR2 1 ;;
zero_loop:
{% endif %}
    {{ add_row(cr.zero ~ '.L', cr.regular_rows if zero_n > 1 else none, 'zero_loop') }}
{% endif %}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.outer }} outer ;;
    HALT ;;
