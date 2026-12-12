    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
{% if in0_d3 < 128 %}
    SET LR4 {{ cr.seq0 }} ; SET LR5 {{ cr.seq1 }} ; SET LR6 {{ cr.seq0 }} ;;
    SET LR7 {{ cr.seq1 }} ;;
{% for j in range((in0_d3 + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ (8 - in0_d3 % 8) % 8 if j == (in0_d3 + 7) // 8 - 1 else 0 }} {% if j > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR4 {{ cr.seq0 }} ; SET LR5 {{ cr.seq1 }} ; SET LR6 {{ cr.seq0 }} ;;
    SET LR7 {{ cr.seq1 }} ;;
    ADDB LRD6 {{ cr.height }} ;;
{% for j in range((in0_d3 + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ (8 - in0_d3 % 8) % 8 if j == (in0_d3 + 7) // 8 - 1 else 0 }} {% if j > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR3 {{ cr.operand }} ; SET LR8 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR10 loop ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR8 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR10 loop ;;
{% endif %}
    HALT ;;
