{# Stream each row, clearing the padding of each final lane chunk. #}
{% macro row(mask, last=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if last %}; INC LR3 1 ; BLT.S LR3 {{ cr.outer_limit }} outer{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
outer:
{% if in0_d1 // 128 <= 32 %}
{% for i in range(in0_d1 // 128) %}
    {{ row(cr.active, loop.last and in0_d1 % 128 == 0) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
full:
    {{ row(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_chunks_limit }} full ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ row(cr.tail, true) }}
{% endif %}
{% if in0_d1 // 128 > 32 and in0_d1 % 128 == 0 %}
    INC LR3 1 ; BLT.S LR3 {{ cr.outer_limit }} outer ;;
{% endif %}
    HALT ;;
