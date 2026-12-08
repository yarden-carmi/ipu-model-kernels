    SET LR0 CR0 ; SET LR7 CR0 ;;
    SUB LR7 LR7 CR1 ;;
    SET LR5 CR0 ;;
spatial:
    SET LR1 CR0 ; SET LR6 CR0 ;;
{% for b in range((in0_d1 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR1 1 ; SUB LR2 LR2 CR1 ;;
channel_{{ b }}:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR2 1 ;;
    MULT.RC.VE LR4 LR2 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR0 1 ; INC LR7 1 ; BLT.S LR2 {{ cr.tail if b == (in0_d1 - 1) // 128 else cr.full }} channel_{{ b }} ;;
{% endfor %}
    INC LR5 1 ;; 
    BLT.S LR5 {{ cr.spatial }} spatial ;;
    HALT ;;
