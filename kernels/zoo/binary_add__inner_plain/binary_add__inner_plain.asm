{% macro addrow() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ;;
{% endmacro %}
{% macro calc(slot) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.scratch }} {% if slot %}LR10{% else %}LR0{% endif %} ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro half(dest) %}
    SET LR6 {{ cr.indices0 }} ; SET LR7 {{ cr.indices1 }} ; SET LR8 {{ cr.indices0 }} ;;
    SET LR9 {{ cr.indices1 }} ; LD.MULT R0 {% if dest %}LR10{% else %}LR0{% endif %} {{ cr.scratch }} ;;
    {% if dest %}ADDBI LRD8 64 ;;{% endif %}
    {% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ;;
    {% if i < 7 %}ADDBI LRD6 8 ; ADDBI LRD8 8 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro group(n) %}
    {% if in0_d3 == 64 %}
    {% for j in range((n + 1) // 2) %}
    {{ calc(0) }}
    {% if 2*j+1 < n %}{{ calc(1) }}{% endif %}
    {{ half(0) }}
    {% if 2*j+1 < n %}{{ half(1) }}{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if 2*j+1 < n %}CR15.L{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    {% endfor %}
    {% else %}
    {% for j in range(n) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    {{ addrow() }}
    {% endfor %}
    {% endif %}
    {% if in0_d3 == 128 %}{% set padding = 9-n %}{% else %}{% set padding = 5-((n+1)//2) %}{% endif %}
    {% for j in range(padding) %}
    {% if in0_d3 == 128 %}INC LR3 1 ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    {% if in0_d3 != 128 %}INC LR3 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR3 CR0 ;;
    {% if in0_d3 == 128 %}DEC LR3 1 ;;{% endif %}
    SET LR10 CR1 ;;
channel_loop:
    SET LR5 CR0 ;;
    {% if in0_d2 // 9 > 0 %}
group_loop:
    {{ group(9) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.group_end }} group_loop ;;
    {% endif %}
    {% if in0_d2 % 9 %}{{ group(in0_d2 % 9) }}{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channel_end }} channel_loop ;;
    HALT ;;
