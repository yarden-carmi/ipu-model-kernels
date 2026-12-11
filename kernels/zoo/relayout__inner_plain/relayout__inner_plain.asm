{# Identical input and output layouts, including per-item row tails. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; DEC LR2 1 ;;
    DEC LR5 1 ;;
item:
    SET LR4 CR0 ;;
{% if in0_d2 // 128 %}
{% if in0_d2 // 128 <= 32 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% for i in range(in0_d2 // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 {% if not loop.last %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% else %}
full:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR4 1 ; BLT.S LR4 LR8 full ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR7 item ;;
    HALT ;;
