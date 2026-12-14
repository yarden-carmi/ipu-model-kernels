{% macro init() %}
    SET LR4 LR8 ; SET LR5 LR9 ; SET LR6 LR10 ;;
    SET LR7 LR11 ;;
{% endmacro %}
{% macro scatter(qf, step) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 16 ;;
{% endmacro %}
{% macro scatter_head() %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 16 ; ADDBI LRD6 16 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 16 ; ADDBI LRD6 16 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 16 ; ADDBI LRD6 16 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR1 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ init() }}
    ADDBI LRD6 1 ;;
    {{ scatter(cr.qf_in0, 8) }}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR14 ;;
{% for h in range(out0_d1) %}
    {% if h % 2 == 0 %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ;;{% endif %}
    MULT.RC.VE LR13 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR4 LR10 ; SET LR5 LR11 ; SET LR6 LR10 ;;
    SET LR7 LR11 ; ADDBI LRD4 {{ 65 if h % 2 else 1 }} ;;
    ADDBI LRD6 1 ;;
    {{ scatter_head() }}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in3 }} ;;
    {{ init() }}
    {{ scatter(cr.qf_in3, 8) }}
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
    {{ init() }}
    ADDBI LRD6 1 ;;
    {{ scatter(cr.qf_in2, 8) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; {% if h % 2 == 1 %}INC LR2 1{% endif %} ;;
{% endfor %}
    HALT ;;
