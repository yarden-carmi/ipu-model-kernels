{% macro move(src, step=8) %}
    MULT.RC.VE LR9 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    INC LR9 128 ; INC LR1 2 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
{% for h in range(2) %}
    {% if h %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;{% endif %}
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    SET LR7 LR13 ; ADDBI LRD4 {{ h * 64 + 32 }} ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR3 CR0 ;;
    {% if h %}INC LR3 1 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR3 ;;
{% endfor %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    INC LR11 63 ;;
    SET LR10 CR0 ;; INC LR10 126 ;;
    SET LR7 CR0 ;; INC LR7 125 ;;
{% for h in range(2) %}
channel{{ h }}:
    SET LR1 CR0 ;;
    {% if h %}INC LR1 1 ;;{% endif %}
    {% for j in range(4) %}
    {% if j < 3 %}
    SET LR4 CR0 ;; DEC LR4 1 ;;
    LD.MULT R0 LR1 {{ cr.in3 }} ;;
pixel{{ h }}_{{ j }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tail }}.L ; INC LR4 1 ; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.in3 }} ; BLT.S LR4 LR7 pixel{{ h }}_{{ j }} ;;
    INC LR4 1 ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tail }}.L ; INC LR1 2 ;;
    {% else %}
    SET LR4 CR0 ;;
pixel{{ h }}_{{ j }}:
    LD.MULT R0 LR1 {{ cr.in3 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in3 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tail }}.L ; INC LR1 2 ;;
    INC LR4 1 ; BLT.S LR4 LR10 pixel{{ h }}_{{ j }} ;;
    SET LR6 CR0 ;; INC LR6 1 ;;
    {% if h %}INC LR6 1 ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tail }}.L ;;
    {% endif %}
    SET LR5 LR2 ;; INC LR5 128 ;; INC LR5 128 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ;;
    {% endfor %}
    INC LR3 1 ; BLT.S LR3 LR11 channel{{ h }} ;;
    INC LR2 128 ;; INC LR2 128 ;; SET LR3 CR0 ;;
{% endfor %}
    HALT ;;
