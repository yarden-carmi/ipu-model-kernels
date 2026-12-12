{% macro move(src, step=8) %}
    MULT.RC.VE LR9 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 {{ step }} ; ADDBI LRD6 8 ;;
{% endmacro %}
{% macro head(h) %}
    SET LR7 {{ cr.hi }} ; ADDBI LRD4 {{ (h % 2)*64 + 32 }} ;;
    MULT.RC.VE LR9 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% for i in range(3) %}{{ move(cr.neg) }}{% endfor %}
    {{ move('CR1', -56) }}
    {% for i in range(3) %}{{ move('CR1') }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ; LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR3 LR11 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 {% if h %}; INC LR3 {{ h }}{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 LR14 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 LR14 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR12 LR14 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ;;
    DEC LR12 1 ;;
pixel:
    SET LR10 LR8 ;;
    {% for h in range(out0_d1 // 2) %}
    {% if h % 2 == 0 %}
    SET LR2 LR1 ;;
    INC LR2 {{ 2 + h // 2 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR9 ;;
    {% endif %}
    SET LR4 {{ cr.lo }} ; SET LR5 {{ cr.hi }} ; SET LR6 {{ cr.lo }} ;;
    {{ head(h) }}
    {% endfor %}
    ADD LR1 LR1 LR15 ; INC LR8 1 ; INC LR11 2 ; BLT.S LR8 LR12 pixel ;;
    HALT ;;
