{% macro part(slot) %}
    SET LR4 {{ cr.indices0 }} ; SET LR5 {{ cr.indices1 }} ; LD.MULT R0 LR1 {{ cr.packed }} ;;
    SET LR6 {{ cr.indices0 }} ; SET LR7 {{ cr.indices1 }} ; INC LR1 1 ;;
    {% for j in range(4) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if j > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% elif slot %}; ADDBI LRD6 {{ slot * 32 }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
add_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ADD LR8 LR1 CR0 ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.packed }} LR8 ; INC LR1 1 ; BLT.S LR8 {{ cr.input_last }} add_loop ;;
    SET LR1 CR0 ;;
loop:
    {% for slot in range(4) %}{{ part(slot) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR8 LR2 CR0 ;;
    INC LR2 1 ; BLT.S LR8 {{ cr.last_row }} loop ;;
    HALT ;;
