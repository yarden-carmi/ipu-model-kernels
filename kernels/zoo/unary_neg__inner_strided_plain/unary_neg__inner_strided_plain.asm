{% macro move(coef, step=8) %}
    MULT.RC.VE LR9 {{ coef }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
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
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR2 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 64 ;;
    INC LR11 128 ;;
    INC LR11 128 ;;
{% for h in range(2) %}
    SET LR3 CR0 ;;
    INC LR3 {{ h + 1 }} ; LD.MULT R1 LR3 {{ cr.tmp }} ;;
    SET LR4 CR0 ; SET LR6 LR2 ;;
    ADD LR6 LR6 LR11 ;;
features{{ h }}:
    SET LR1 CR0 ;;
    INC LR1 {{ h }} ;;
    {% for tile in range(4) %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; INC LR8 {{ 125 if tile == 3 else 126 }} ;;
    LD.MULT R0 LR1 {{ cr.in3 }} ;;
gather{{ h }}_{{ tile }}:
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR1 2 ; INC LR7 1 ; LD.MULT R0 LR1 {{ cr.in3 }} ; BLT.S LR7 LR8 gather{{ h }}_{{ tile }} ;;
    {% if tile == 3 %}
    SET LR9 LR4 ;;
    INC LR9 128 ; INC LR7 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR2 1 ; INC LR6 1 ;;
    {% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 LR10 features{{ h }} ;;
    SET LR2 LR6 ;;
{% endfor %}
    HALT ;;
