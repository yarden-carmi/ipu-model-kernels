{% macro row(j) %}
{% set pack = 128 // in0_d3 %}
{% set h = j * (in0_d2 - 1) // (out0_d2 - 1) %}
{% set rem = j * (in0_d2 - 1) % (out0_d2 - 1) %}
{% set hi = [h + 1, in0_d2 - 1] | min %}
    SET LR1 LR0 ;;
    INC LR1 {{ h // pack }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR1 LR0 ;;
    INC LR1 {{ hi // pack }} ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 {{ (h % pack) * in0_d3 }} ; SET LR4 CR0 ;;
    INC LR4 {{ 128 + (hi % pack) * in0_d3 }} ;;
width_{{ j }}:
    MULT.EE LR2 {% if rem %}{{ cr.half }}{% else %}CR1{% endif %} 0 LR7 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;;
{% if rem %}
    MULT.EE LR4 {{ cr.half }} 0 LR7 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ;;
{% endif %}
    INC LR3 1 ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR3 {{ cr.width }} width_{{ j }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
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
