{% macro group(n) %}
{% set total = n * out0_d3 %}
{% set rows = ((14 * out0_d3 + 255) // 256) * 2 %}
{% for r in range(rows) %}
{% set rem = total - r * 128 %}
{% if rem >= 128 %}{% set ds = cr.full %}
{% elif rem <= 0 %}{% set ds = cr.empty %}
{% elif n == 14 %}{% set ds = cr.packtail %}
{% else %}{% set ds = cr.finaltail %}{% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
channel:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for g in range((out0_d2 + 13) // 14) %}
{{ group([14, out0_d2 - g * 14] | min) }}
{% endfor %}
    INC LR2 2 ; INC LR3 1 ; BLT.S LR3 {{ cr.lastchannel }} channel ;;
    HALT ;;
