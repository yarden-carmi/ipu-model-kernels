{# out[c,h,d] = in0[c,h,d] * in1[h,d]; row (c,h) = 128 lanes d; c = d1 (out0_d1), h = d2 (out0_d2); rows in0[c*H+h] #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
    ADD LR3 LR3 {{ cr.wrapl }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
hloop:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; SUB LR3 LR3 {{ cr.wrapx }} ; SET LR4 CR0 ;;
{% if out0_d1 > 1 %}
cloop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.d2 }} ; ADD LR3 LR3 {{ cr.d2 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.cm }} cloop ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; {% if out0_d1 > 1 %}SUB LR2 LR2 {{ cr.wrapl }}{% else %}ADD LR2 LR2 CR1{% endif %} ; ADD LR3 LR3 {{ cr.d2 }} ; BLT.S LR1 {{ cr.nh }} hloop ;;
    HALT ;;
