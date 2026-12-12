{% macro move(coef, step=8) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    INC LR9 128 ;;
    LD.MULT R1 LR0 {{ cr.in1 }} ;;
{% for h in range(2) %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 2 ; INC LR2 {{ h }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ; SET LR4 LR12 ; SET LR5 LR13 ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; SET LR6 LR12 ; SET LR7 LR13 ; ADDBI LRD4 {{ h * 64 + 32 }} ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in2 }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    SET LR2 LR10 ;;
    {% if h %}ADD LR2 LR2 LR11 ;; ADD LR2 LR2 LR11 ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ADD LR2 LR2 LR11 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endfor %}
{% for h in range(2) %}
    SET LR3 CR0 ; SET LR2 CR0 ;;
    {% if h %}INC LR3 1 ; ADD LR2 LR2 LR11 ;; ADD LR2 LR2 LR11 ;;{% endif %}
    DEC LR3 2 ; DEC LR2 1 ;;
    SET LR4 LR2 ;; ADD LR4 LR4 LR11 ;;
    SET LR5 CR0 ;;
copy{{ h }}:
    LD.MULT R0 LR3 {{ cr.in3 }} ; INC LR3 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR5 1 ; BLT.S LR5 LR14 copy{{ h }} ;;
{% endfor %}
    HALT ;;
