{% macro row(ds, next, last) %}
    MULT.RC.VV LR0 R0 0 LR3 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR3 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if next %}; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 {% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR3 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 {% if last %}; INC LR12 1 ; BLT.S LR12 LR13 height{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; DEC LR11 1 ; SET LR13 {{ cr.height }} ;;
    DEC LR13 1 ; SET LR14 {{ cr.blocks }} ;;
    DEC LR14 1 ; DEC LR10 1 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
height:
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ;;
{% for i in range((in0_d3 + 127) // 128) %}
    {{ row(cr.tail if loop.last else cr.active, not loop.last, loop.last) }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 LR14 channel ;;
    HALT ;;
