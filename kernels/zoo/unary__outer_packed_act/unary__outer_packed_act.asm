{% if in0_d3 % 2 == 0 and (in0_d2 * 2 <= 128 or (in0_d2 * 2) % 128 == 0) and in0_d0 * in0_d1 * (in0_d3 // 2) * ((in0_d2 * 2 + 127) // 128) > 1 %}
    DEC LR2 1 ; DEC LR9 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR9 row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
{% else %}
{% macro group(partial) %}
{% for i in range((in0_d2 * 2 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {% if partial and i * 128 >= in0_d2 %}CR0{% else %}CR1{% endif %} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {% if partial and i == (in0_d2 - 1) // 128 %}{{ cr.partial }}.L{% elif not partial and loop.last %}{{ cr.out_ds }}.L{% else %}{{ cr.active }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    DEC LR2 1 ; SET LR3 CR0 ;;
plane:
    SET LR4 CR0 ;;
{% if in0_d3 // 2 > 0 %}
group:
    {{ group(false) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.groups }} group ;;
{% endif %}
{% if in0_d3 % 2 %}
    {{ group(true) }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_limit }} plane ;;
    HALT ;;
{% endif %}
