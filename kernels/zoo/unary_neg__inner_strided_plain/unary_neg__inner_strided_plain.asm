{% macro move(src, step=8) %}
    MULT.RC.VE LR9 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    INC LR9 128 ; INC LR1 2 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    INC LR14 127 ;;
    INC LR14 127 ;;
    INC LR14 127 ;;
    INC LR14 3 ;;
    SET LR15 LR14 ;;
    INC LR15 1 ;;
{% for h in range(2) %}
    {% if h %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;{% endif %}
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    SET LR7 LR13 ; ADDBI LRD4 {{ h * 64 + 32 }} ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR3 CR0 ;;
    {% if h %}INC LR3 1 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; SET LR10 LR14 ;;
    {% if h %}ADD LR10 LR10 LR15 ;; ADD LR10 LR10 LR15 ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 LR15 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% endfor %}
    SET LR1 CR0 ; SET LR2 CR0 ; DEC LR14 1 ;;
copy:
    LD.MULT.CYCLIC LR1 {{ cr.in3 }} LR0 ; ADD LR3 LR2 LR15 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 2 ; INC LR2 1 ; BLT.S LR2 LR14 copy ;;
    ADD LR2 LR2 LR15 ;;
    INC LR2 1 ; SET LR1 CR0 ;;
    INC LR1 1 ; ADD LR14 LR14 LR15 ;;
    ADD LR14 LR14 LR15 ;;
copy2:
    LD.MULT.CYCLIC LR1 {{ cr.in3 }} LR0 ; ADD LR3 LR2 LR15 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 2 ; INC LR2 1 ; BLT.S LR2 LR14 copy2 ;;
    SET LR0 CR0 ;;
    HALT ;;
