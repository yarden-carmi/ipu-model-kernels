{% set nch = (in0_d3 + 127) // 128 %}
{% macro chunk(col) %}
{% set remain = [128, in0_d3 - col * 128] | min %}
    SET LR4 LR1 ;;
{% if col %}
    INC LR4 {{ col }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% else %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% endif %}
    SET LR6 CR0 ;;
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
    SET LR3 CR0 ;;
group:
{% for c in range(nch) %}
{{ chunk(c) }}
{% endfor %}
    INC LR1 {{ nch }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
