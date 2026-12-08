    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 == 1 and (out0_d1 + 63) // 64 <= 32 %}
loop_fast:
{% for g in range((out0_d1 + 63) // 64) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastmask if loop.last else cr.fullmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if loop.last %}; BLT.S LR1 {{ cr.lastrow }} loop_fast{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR3 1 ;;
    BEQ LR3 {{ cr.groups }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.fullmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR3 CR0 ;;
next:
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
{% endif %}
