{% macro move(coef, step=8) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
{% for h in range(2) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR1 2 ; INC LR11 {{ h }} ;;
    {% if h %}INC LR3 128 ;; INC LR3 128 ;;{% endif %}
loop_{{ h }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ; SET LR4 LR12 ; SET LR5 LR13 ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR6 LR12 ; SET LR7 LR13 ; ADDBI LRD4 {{ h * 64 + 32 }} ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ; INC LR1 4 ; INC LR2 1 ; INC LR10 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR11 2 ;;
    INC LR3 128 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    DEC LR3 127 ;;
    BLT.S LR10 {{ cr.limit }} loop_{{ h }} ;;
{% endfor %}
    HALT ;;
