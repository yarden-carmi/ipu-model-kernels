{% macro row(mask, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR3 1 ; BLT.S LR3 {{ cr.item_last }} item{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if in0_d3 % 128 == 0 %}
{% if numel > in0_d3 or in0_d3 > 128 %}
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.copy_penultimate }} copy ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
item:
{% if (in0_d3 + 127) // 128 > 32 %}
    SET LR4 CR0 ;;
full_chunks:
    {{ row(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_chunk_limit }} full_chunks ;;
    {{ row(cr.copy_tail, true) }}
{% else %}
{% for chunk in range((in0_d3 + 127) // 128) %}
    {{ row(cr.copy_tail if loop.last else cr.active, loop.last) }}
{% endfor %}
{% endif %}
{% endif %}
    HALT ;;
