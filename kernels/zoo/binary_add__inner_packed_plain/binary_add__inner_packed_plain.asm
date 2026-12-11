{% set w = in0_d3 %}
{% set h = in0_d2 %}
{% set period = 1 if w % 128 == 0 else (2 if w % 64 == 0 else 4) %}
{% set repeats = h // (9 * period) %}
{% set rest = h % (9 * period) %}
{% set group_rows = (9 * w + (-w) % 256 + 127) // 128 %}
{% macro block(start, valid) %}
{% if valid > 0 %}
    ADD LR1 LR9 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 {{ start // 128 }} ; INC LR5 {{ start % 128 }} ;;
{% if start % 128 + valid > 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR2 ; INC LR1 1 ;;
{% endif %}
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR7 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if valid == 128 %}CR15{% elif valid == w %}{{ cr.mask1 }}{% elif valid == 2*w %}{{ cr.mask2 }}{% else %}{{ cr.mask3 }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR3 1 ;;
{% else %}
    SET LR7 LR3 ; LD.MULT R0 LR3 {{ cr.operand }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.maskzero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR3 1 ;;
{% endif %}
{% endmacro %}
{% macro groups(count, height) %}
{% for g in range(count) %}
{% for r in range(group_rows) %}
{% set valid = [128, [0, ([9, height - 9*g] | min) * w - r*128] | max] | min %}
    {{ block(g * 9 * w + r * 128, valid) }}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR8 CR0 ;;
channel:
    ADD LR9 LR8 CR0 ; SET LR6 CR0 ;;
{% if repeats > 0 %}
group_loop:
    {{ groups(period, period * 9) }}
    INC LR9 {{ (period * 9 * w) // 128 }} ; INC LR6 1 ; BLT.S LR6 {{ cr.repeat_limit }} group_loop ;;
{% endif %}
{% if rest %}
    {{ groups((rest + 8) // 9, rest) }}
{% endif %}
    ADD LR8 LR8 {{ cr.channel_rows }} ; INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
    HALT ;;
