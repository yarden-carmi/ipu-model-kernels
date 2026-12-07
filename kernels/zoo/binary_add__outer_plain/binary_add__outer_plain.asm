    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1,5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    MULT.VE LR3 CR0 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.unit }} ; INC LR2 128 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
{% if rows <= 32 %}
    SET LR5 {{ cr.minus_one }} ;;
{% for row in range(rows) %}
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR2 {{ cr.half }} 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if not loop.last %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR3{% endif %} ;;
    INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endfor %}
    HALT ;;
{% else %}
loop:
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR2 {{ cr.half }} 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BEQ LR1 {{ cr.last }} final ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR3 ; BEQ LR3 CR0 loop ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% endif %}
