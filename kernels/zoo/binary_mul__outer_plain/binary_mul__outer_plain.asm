{% macro block(n, idx) %}
    SUB LR4 LR0 CR1 ; LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% if n > 1 %}
block_{{ idx }}:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.full_end if n == 128 else cr.tail_end }} block_{{ idx }} ;;
{% endif %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR6 LR0 CR1 ;;
width:
    SUB LR3 LR0 CR1 ;;
{% for i in range((inner + 127) // 128) %}
    {{ block(128 if inner - i * 128 >= 128 else inner - i * 128, i) }}
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.width_end }} width ;;
    HALT ;;
