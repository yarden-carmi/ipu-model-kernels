    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
    LD.MULT R0 LR0 {{ cr.floor }} ; DEC LR3 1 ;;
group:
{% for i in range((in0_d1 + 127) // 128) %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.tail if loop.last else cr.active_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 {% if loop.last %}; BLT.S LR2 LR6 group{% endif %} ;;
{% endfor %}
    HALT ;;
