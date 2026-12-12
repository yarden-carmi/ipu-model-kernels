    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; INC LR5 128 ; INC LR6 128 ;;
channel:
{% for g in range((in0_d2 + 8) // 9) %}
{% set count = [9, in0_d2 - 9*g] | min * in0_d3 %}
{% for j in range((count + 127) // 128) %}
{% set pos = g * 9 * in0_d3 + j * 128 %}
{% if in0_d3 == 32 %}
{% for q in range(([128, count - j*128] | min + 31) // 32) %}
{% set y = g*9 + j*4 + q %}
    SET LR3 LR1 ; SET LR8 {{ cr.seq0 }} ; SET LR9 {{ cr.seq1 }} ;;
    INC LR3 {{ y // 2 }} ; SET LR10 {{ cr.seq0 }} ; SET LR11 {{ cr.seq1 }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    ADDBI LRD8 {{ (y % 2) * 32 }} ; ADDBI LRD10 {{ q * 32 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% for z in range(3) %}
    ADDBI LRD8 8 ; ADDBI LRD10 8 ; MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% endfor %}
{% endfor %}
    LD.MULT R1 LR2 {{ cr.operand }} ;;
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if (count - j*128) >= 128 %}CR15{% elif g == (in0_d2 + 8)//9 - 1 %}{{ cr.final_tail }}{% else %}{{ cr.group_tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% else %}
    SET LR3 LR1 ; SET LR4 CR0 ;;
    INC LR3 {{ pos // 128 }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if pos % 128 %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR5 ;;
{% endif %}
    INC LR4 {{ pos % 128 }} ; SET LR12 LR2 ; LD.MULT R1 LR2 {{ cr.operand }} ; MULT.RC.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if (count - j*128) >= 128 %}CR15{% elif g == (in0_d2 + 8)//9 - 1 %}{{ cr.final_tail }}{% else %}{{ cr.group_tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% for k in range(((9 * in0_d3 + ((-9 * in0_d3) % 1024)) // 128) - ((count + 127) // 128)) %}
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
{% endfor %}
    INC LR1 {{ ((in0_d2 + 1) // 2) * ((2 * in0_d3 + 127) // 128) }} ; INC LR7 1 ; BLT.S LR7 {{ cr.channels }} channel ;;
    HALT ;;
