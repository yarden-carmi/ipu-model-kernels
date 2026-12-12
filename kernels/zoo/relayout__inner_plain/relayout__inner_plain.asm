{% macro copy(mask, last=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if last %}; BLT.S LR4 {{ cr.groups }} group ; INC LR4 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ; SET LR4 CR0 ;;
group:
{% if in0_d3 // 128 %}
{% if in0_d3 // 128 <= 32 %}
{% for chunk in range(in0_d3 // 128) %}
    {{ copy(cr.full_ds, loop.last and in0_d3 % 128 == 0) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
full:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR3 {{ cr.chunks }} full ; INC LR3 1 ;;
{% endif %}
{% endif %}
{% if in0_d3 % 128 %}
    {{ copy(cr.tail, true) }}
{% endif %}
{% if in0_d3 // 128 > 32 and in0_d3 % 128 == 0 %}
    BLT.S LR4 {{ cr.groups }} group ; INC LR4 1 ;;
{% endif %}
    HALT ;;
