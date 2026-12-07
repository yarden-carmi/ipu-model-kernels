    SET LR1 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
row_loop:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
channel_loop:
    SET LR3 LR1 ; SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% for x in range(out0_d3) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if x > 0 %}; ADDBI LRD6 1{% endif %} {% if x + 1 < out0_d3 %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }}{% else %}; LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR10 LR2{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; ADDBI LRD4 1 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.channels }} channel_loop ;;
    INC LR1 {{ out0_d3 }} ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} row_loop ;;
    HALT ;;
