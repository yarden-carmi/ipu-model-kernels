    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR1 ; SET LR5 CR0 ;;
row:
{% for tile in range((in0_d3 + 127) // 128) %}
    ADD LR6 LR0 {{ cr.tiles }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    MULT.RC.VE LR4 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.RC.VE LR4 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR5 ; INC LR0 1 ;;
    {% if not loop.last %}INC LR5 1 ;;{% endif %}
{% endfor %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 2 ;;
{% for tile in range((in0_d3 + 127) // 128) %}
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off {{ 'LR3' if tile == 0 else 'LR6' }} ; INC LR5 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR0 LR0 {{ cr.tiles }} ; INC LR2 1 ;;
    SET LR5 CR0 ; INC LR1 1 ; BLT.S LR2 {{ cr.total }} row ;;
    HALT ;;
