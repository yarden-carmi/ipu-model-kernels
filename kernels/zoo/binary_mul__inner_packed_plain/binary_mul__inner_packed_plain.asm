{% set full_rows = in0_d2 // pack %}
{% set tail_width = (in0_d2 % pack) * in0_d3 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR2 LR0 CR1 ; SET LR5 CR0 ;;
scale_block:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
channel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% for r in range(full_rows) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if not loop.last or tail_width %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% endfor %}
{% if tail_width %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR5 1 ; INC.MODP2 LR3 CR1 7 ; BEQ LR5 {{ cr.last_channel }} done ;;
    BNE LR3 CR0 channel ;;
    INC LR4 1 ; B scale_block ;;
done:
    HALT ;;
