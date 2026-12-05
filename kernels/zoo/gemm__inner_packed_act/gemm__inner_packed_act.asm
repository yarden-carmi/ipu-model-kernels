{% macro coeff() %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1
{%- endmacro %}
{% macro step(last) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coeff() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %}; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }}{% elif k <= 32 %}; BNE LR7 CR1 full_tile{% endif %} ;;
{% if not last %}    {{ coeff() }} ;;
{% endif %}
{% endmacro %}
{% if k > 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR6 {{ cr.n }} ; SET LR9 CR0 ;;
    DEC LR5 1 ;;
channel:
    SET LR12 CR0 ; SET LR7 {{ cr.tiles }} ;;
tile:
    SET LR11 LR9 ; SET LR4 LR12 ; SET LR14 CR0 ;;
    INC LR14 {{ chunks }} ; DEC LR11 1 ; SUB LR4 LR4 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
chunk:
    SET LR2 CR0 ; SET LR3 LR1 ;;
{% if k % 128 %}
    BNE LR14 CR1 load_coeff ;;
    SET LR3 CR0 ;;
    INC LR3 {{ k % 128 }} ;;
load_coeff:
{% endif %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.w }} ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }} ; DEC LR3 1 ;;
reduce:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 LR1 ; BLT.S LR2 LR3 next_scalar ;;
    DEC LR14 1 ; BNE LR14 CR1 chunk ;;
    BNE LR7 CR1 full_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    HALT ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR7 1 ; B tile ;;
next_scalar:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }} ; DEC LR2 127 ; B reduce ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR6 {{ cr.n }} ; DEC LR5 1 ;;
channel:
    SET LR12 CR0 ; SET LR7 {{ cr.tiles }} ;;
tile:
    SET LR11 LR9 ; SUB LR4 LR12 {{ cr.tiles }} ;;
    DEC LR11 1 {% if k > 32 %}; SET LR14 CR0{% endif %} ;;
    {{ coeff() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ coeff() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }} ;;
    {{ coeff() }} {% if k > 32 %}; SET LR14 {{ cr.k }}{% endif %} ;;
{% if k <= 32 %}
{% for i in range(k) %}{{ step(loop.last) }}{% endfor %}
{% else %}
reduce:
    {{ step(true) }}
    DEC LR14 1 ; BEQ LR14 CR1 finish ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }} ;;
    {{ coeff() }} ; B reduce ;;
finish:
{% endif %}
{% if k > 32 %}    BNE LR7 CR1 full_tile ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    HALT ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR7 1 ; B tile ;;
{% endif %}
