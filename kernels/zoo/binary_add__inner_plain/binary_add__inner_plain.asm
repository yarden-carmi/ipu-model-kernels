{% macro unrolled_row(last) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR9 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if last %}{{ cr.tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR4 1 {% if not last %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; INC LR2 128 ;;
channel:
    SET LR4 LR3 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ;;
height:
    {% if (in0_d3 + 127) // 128 <= 32 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% for k in range((in0_d3 + 127) // 128) %}
    {{ unrolled_row(loop.last) }}
    {% endfor %}
    {% else %}
    SET LR7 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR9 LR4 ;;
    {% if in0_d3 % 128 != 0 and in0_d3 > 128 %}
    INC LR7 1 ; BEQ LR7 {{ cr.last_chunk }} chunk_tail ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR7 {{ cr.last_chunk }} chunk ;;
chunk_tail:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR4 1 ;;
    {% else %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR4 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.last_chunk }} chunk ;;
    {% endif %}
    {% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.last_h }} height ;;
    ADD LR4 LR4 {{ cr.nstride }} ;;
    SUB LR4 LR4 {{ cr.plane }} ; INC LR5 1 ; BLT.S LR5 {{ cr.last_n }} batch ;;
    ADD LR3 LR3 {{ cr.plane }} ; INC LR8 1 ; BLT.S LR8 {{ cr.last_c }} channel ;;
    HALT ;;
