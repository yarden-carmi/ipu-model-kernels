{% if broadcast == 'none' and in0_d3 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; DEC LR2 1 ;;
    DEC LR0 1 ; DEC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
row:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.height_last }} next ;;
    HALT ;;
next:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ; BLT.S LR14 CR1 row ;;
{% else %}
{% macro product(ds, looping=false) %}
{% if broadcast != 'col' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
{% if broadcast == 'col' %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if looping %}; INC LR6 1 ; BLT.S LR6 {{ cr.width_last }} width{% endif %} ;;
{% else %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if looping %}; INC LR6 1 ; BLT.S LR6 {{ cr.width_last }} width{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR1 ; SET LR14 CR0 ; DEC LR2 1 ;;
    DEC LR0 1 ; DEC LR1 1 ;;
channel:
{% if broadcast == 'col' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
{% endif %}
    SET LR5 CR0 ;;
height:
{% if in0_d3 > 128 %}
    SET LR6 CR1 ;;
width:
    {{ product(cr.sixtyfour, true) }}
{% endif %}
    {{ product(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 LR11 height ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
