    SET LR0 CR0 ; SET LR1 {{ cr.batches }} ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
batch:
    SET LR6 {{ cr.channels }} ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
channel:
    SET LR11 {{ cr.width }} ; SET LR13 CR0 ; SET LR15 LR7 ;;
spatial:
    SET LR7 LR15 ; ADD LR4 LR2 LR13 ; SET LR12 {{ cr.reduction }} ;;
    SUB LR4 LR4 {{ cr.channel_step }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
chunk:
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ; DEC LR3 1 ; INC LR8 127 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.channel_step }} ;;
mac:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR8 1 ; DEC LR12 1 ; BEQ LR12 CR1 final_mac ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.channel_step }} ; BLT.S LR3 {{ cr.lastlane }} mac ;;
    SUB LR4 LR4 {{ cr.channel_step }} ;;
    B chunk ;;
final_mac:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
finish:
{% if out0_d2 % 2 %}
    BEQ LR11 CR1 odd_store ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; DEC LR11 1 ;;
{% if out0_d2 % 2 %}
    B stored ;;
odd_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; DEC LR11 1 ;;
stored:
{% endif %}
    BNE LR11 CR0 spatial ;;
    DEC LR6 1 ;;
    BNE LR6 CR0 channel ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ;;
    BNE LR1 CR0 batch ;;
    HALT ;;
