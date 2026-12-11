{% macro row(j) %}
{% set den = [out0_d2 - 1, 1] | max %}
{% set h = j * (in0_d2 - 1) // den %}
{% set rem = j * (in0_d2 - 1) % den %}
{% set hi = [h + 1, in0_d2 - 1] | min %}
    SET LR1 LR0 ; SET LR2 LR0 ; SET LR3 CR0 ;;
{% set offlo = h * in0_d3 * ((in0_d1 + 127) // 128) %}
{% set offhi = hi * in0_d3 * ((in0_d1 + 127) // 128) %}
{% for k in range(offlo // 255) %}
    INC LR1 255 ;;
{% endfor %}
    INC LR1 {{ offlo % 255 }} ;;
{% for k in range(offhi // 255) %}
    INC LR2 255 ;;
{% endfor %}
    INC LR2 {{ offhi % 255 }} ;;
width_{{ j }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if rem %}
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR7 {% if rem %}{{ cr.half }}{% else %}CR1{% endif %} 0 LR7 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if rem %}
    MULT.VE LR8 {{ cr.half }} 0 LR7 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    INC LR5 1 ; BLT.S LR3 {{ cr.width }} width_{{ j }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
plane:
{% for a in range((out0_d2 + 1) // 2) %}
{% for b in range(2) %}
{% set j = a * 2 + b %}
{% if j < out0_d2 %}{{ row(j) }}{% endif %}
{% endfor %}
{% endfor %}
    ADD LR0 LR0 {{ cr.inrows }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.planes }} plane ;;
    HALT ;;
