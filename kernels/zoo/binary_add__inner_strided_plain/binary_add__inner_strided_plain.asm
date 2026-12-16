    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ;;
{% for c in range(out0_d1) %}
    SET LR1 CR0 ; SET LR5 {{ cr.blk }} ;;
    INC LR1 {{ c }} ;;
row_{{ c }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR1 LR1 {{ cr.step }} ; DEC LR5 1 ;;
    INC LR4 1 ; BNE LR5 CR0 row_{{ c }} ;;
{% endfor %}
    HALT ;;
