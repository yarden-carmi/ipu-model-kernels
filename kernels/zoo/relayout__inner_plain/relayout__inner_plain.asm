{% if (in0_d2 + 127) // 128 <= 32 %}
{% macro row(last) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail if last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if last %} ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} group{% endif %} ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
group:
{% for i in range((in0_d2 + 127) // 128) %}
    {{ row(loop.last) }}
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
group:
    SET LR2 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; BEQ LR2 {{ cr.last_chunk }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ LR0 CR0 chunk ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} group ;;
    HALT ;;
{% endif %}
