{% if in0_d3 < 128 %}
{% macro gather() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 {{ cr.idx0 }} ; SET LR5 {{ cr.idx1 }} ;;
{% for j in range(in0_d3 // 8) %}
{% if j > 0 %}    ADDBI LRD4 8 ; ADDBI LRD6 8 ;; {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if j == 0 %}; INC LR1 1 {% endif %};;
{% endfor %}
    ADDBI LRD6 8 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
packed_loop:
    SET LR6 {{ cr.idx0 }} ; SET LR7 {{ cr.idx1 }} ;;
{% for i in range(pack) %}
    {{ gather() }}
{% endfor %}
    LD.MULT R1 LR3 {{ cr.operand }} ; ADD LR8 LR3 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_out }} packed_loop ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} loop ;;
    HALT ;;
{% endif %}
