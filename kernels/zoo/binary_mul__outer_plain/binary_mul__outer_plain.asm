    SET LR1 LR8 ; SET LR2 LR8 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
{% if height_blocks == 0 %}
fast_plane:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
fast_channel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.channels }} fast_next ;;
    SET LR3 CR0 ; INC LR6 1 ; BLT.S LR6 {{ cr.planes }} fast_plane ;;
    HALT ;;
fast_next:
    INC LR4 1 ;;
    BNE LR4 {{ cr.lanes }} fast_channel ;;
    SET LR4 CR0 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ; B fast_channel ;;
{% else %}
plane:
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    SET LR7 CR0 ;;
height:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    BGE.S LR7 {{ cr.height_full }} height_tail ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.height_blocks }} height ;;
height_tail:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR3 {{ cr.channels }} next_channel ;;
    SET LR3 CR0 ; INC LR6 1 ; BLT.S LR6 {{ cr.planes }} plane ;;
    HALT ;;
next_channel:
    BNE LR4 {{ cr.lanes }} channel ;;
    SET LR4 CR0 ; INC LR5 1 ; B channel ;;
{% endif %}
