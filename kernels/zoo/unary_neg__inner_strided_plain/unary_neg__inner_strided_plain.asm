{% macro move(coef, step=8) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 2 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ; SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
{% for h in range(2) %}
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; SET LR7 LR13 ; ADDBI LRD4 {{ h * 64 + 32 }} ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {% if h %}ADD LR3 LR2 {{ cr.rows }}{% else %}SET LR3 LR2{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if not h %}; SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12{% endif %} ;;
{% endfor %}
    ADD LR1 LR1 {{ cr.step }} ; INC LR2 1 ; BLT.S LR2 {{ cr.last }} row ;;
    HALT ;;
