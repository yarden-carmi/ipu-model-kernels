    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
{% if in0_d3 == 64 and in0_d2 % 4 == 0 %}
packed_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR8 {{ cr.indices0 }} ; SET LR9 {{ cr.indices1 }} ; INC LR1 1 ;;
    SET LR10 {{ cr.indices0 }} ;;
    SET LR11 {{ cr.indices1 }} ;;
    {% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if not loop.first %}; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
    {% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 {{ cr.indices0 }} ; SET LR9 {{ cr.indices1 }} ;;
    SET LR10 {{ cr.indices64 }} ; SET LR11 {{ cr.indices68 }} ; INC LR1 1 ;;
    {% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if not loop.first %}; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
    {% endfor %}
    LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_out }} packed_loop ;;
{% else %}
plain_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR4 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_out }} plain_loop ;;
{% endif %}
    HALT ;;
