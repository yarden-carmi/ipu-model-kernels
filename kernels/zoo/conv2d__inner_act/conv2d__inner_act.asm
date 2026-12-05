{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{# LR1 is the input channel base, LR2 output row, LR3 weight base,
   LR4 pair index, LR5 channel index. #}
{% macro row(which, top) %}
    SET LR6 LR3 ; SET LR7 LR1 ; SET LR8 CR0 ;;
    {% if which %} INC LR7 2 ;; {% endif %}
    {% if not top %} DEC LR7 1 ;; {% endif %}
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    INC LR6 1 ;;
    {% if top %} INC LR6 6 ;; {% endif %}
    {% for y in range(3) %}
    {% if not (top and y == 0) %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR10 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR11 ;;
    INC LR7 1 ;;
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    {% for x in range(3) %}
    MULT.RC.VE {{ ['LR12','LR10','LR13'][x] }} LR0 0 {{ ['LR14','LR0','LR15'][x] }} {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    MULT.RC.VE {{ ['LR12','LR10','LR13'][x] }} LR0 0 {{ ['LR14','LR0','LR15'][x] }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.weights }}{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE relu {{ full }} {{ qi }} {{ cr.temp }} {{ 'LR0' if which == 0 else 'LR14' }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR10 128 ; INC LR11 255 ; INC LR12 127 ;;
    INC LR13 129 ; INC LR14 1 ; DEC LR15 1 ;;
    INC LR11 1 ;;
channel:
    SET LR4 CR0 ;;
pair:
    BEQ LR4 CR0 top ;;
    {{ row(0, false) }}
    B second ;;
top:
    {{ row(0, true) }}
second:
    {{ row(1, false) }}
    LD.MULT.CYCLIC LR0 {{ cr.temp }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; LD.MULT.CYCLIC LR14 {{ cr.temp }} LR10 ;;
    SET LR6 {{ cr.src0 }} ; SET LR7 {{ cr.src1 }} ; SET LR8 {{ cr.dst0 }} ;;
    SET LR9 {{ cr.dst1 }} ;;
    {% for i in range(out0_d3 // 8) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 0 ;;
    {% if not loop.last %}ADDBI LRD6 16 ; ADDBI LRD8 8 ;;{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 4 ; INC LR4 1 ; BLT.S LR4 {{ cr.pairlast }} pair ;;
    INC LR3 20 ; INC LR5 1 ; BLT.S LR5 {{ cr.lastchannel }} channel ;;
    HALT ;;
