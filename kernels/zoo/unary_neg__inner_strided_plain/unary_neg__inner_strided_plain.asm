{% macro move(coef, step=8, load=false) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 {% if load %}; LD.MULT R1 LR8 {{ cr.in1 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
{% for h in range(2) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ;;
    INC LR1 2 ; INC LR2 {{ h }} ;;
    {% if h %} ADD LR3 LR3 LR15 ;; ADD LR3 LR3 LR15 ;; {% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ; SET LR4 LR12 ; SET LR5 LR13 ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; SET LR6 LR12 ; SET LR7 LR13 ; ADDBI LRD4 {{ h * 64 + 32 }} ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(2) %}{{ move('CR1') }}{% endfor %}
    {{ move('CR1', 8, true) }}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in2 }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ADD LR3 LR3 LR14 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 LR15 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR2 CR0 ;;
    INC LR2 {{ h }} ;;
    {% if h %} ADD LR3 LR3 LR15 ;; ADD LR3 LR3 LR15 ;; {% endif %}
loop{{ h }}:
    LD.MULT R0 LR2 {{ cr.in3 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; INC LR2 2 ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR3 LR3 LR15 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SUB LR3 LR3 LR15 ;;
    INC LR3 1 ; BLT.S LR8 LR14 loop{{ h }} ;;
{% endfor %}
    HALT ;;
