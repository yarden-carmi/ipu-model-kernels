    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR4 CR0 ;;
{% if out0_d3 <= 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
row:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; BLT.S LR4 {{ cr.lastpixel }} row ;;
{% else %}
row:
    SET LR5 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if (out0_d3 + 127) // 128 > 1 %}
    BEQ LR5 {{ cr.lastblock }} last_chunk ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ; INC LR5 1 ; B chunk ;;
last_chunk:
{% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.lastpixel }} row ;;
{% endif %}
    INC LR2 2 ; INC LR3 1 ; BLT.S LR3 {{ cr.lastchannel }} channel ;;
    HALT ;;
