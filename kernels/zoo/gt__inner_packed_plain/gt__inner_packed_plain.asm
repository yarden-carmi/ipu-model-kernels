{% macro chunk(row, col) %}
{% set pos = row * in0_d2 + col * 128 %}
{% set remain = [128, in0_d2 - col * 128] | min %}
    SET LR4 LR1 ;;
    INC LR4 {{ pos // 128 }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if pos % 128 + remain > 128 %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
{% endif %}
    SET LR6 CR0 ;;
    INC LR6 {{ pos % 128 }} ;;
    MULT.RC.VE LR6 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.boost }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {% if remain < 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
group:
{% for r in range(4) %}
{% for c in range((in0_d2 + 127) // 128) %}
{{ chunk(r, c) }}
{% endfor %}
{% endfor %}
    INC LR1 {{ (4 * in0_d2) // 128 }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
