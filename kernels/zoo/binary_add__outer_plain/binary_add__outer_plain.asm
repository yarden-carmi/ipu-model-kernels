    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 {{ cr.minus_one }} ;;
    INC LR2 128 ; SET LR6 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR3 CR0 ;;
column:
{% if in0_d1 <= 32 %}
    ADD LR1 LR6 LR3 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.operand }} ;;
{% for c in range(in0_d1) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 {% if not loop.last %}; ADD LR1 LR1 {{ cr.period }}{% endif %} ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if not loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
    ADD LR1 LR6 LR3 ; SET LR5 CR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR4 1 ; INC LR5 1 ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR1 LR1 {{ cr.period }} ; BLT.S LR5 {{ cr.channels }} channel ;;
{% endif %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.period }} column ;;
    ADD LR6 LR6 {{ cr.plane }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
