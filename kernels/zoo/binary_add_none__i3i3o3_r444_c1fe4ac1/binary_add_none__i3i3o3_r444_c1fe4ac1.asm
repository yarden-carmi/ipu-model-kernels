    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 {{ cr.neg_one }} ;;
batch_loop:
    SET LR7 LR8 ; SET LR6 CR0 ;;
height_loop:
    SET LR5 LR7 ; SET LR4 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% if out0_d1 > 1 %}
channel_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR4 1 ; INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; ADD LR5 LR5 {{ cr.height }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR4 {{ cr.channel_limit }} channel_loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR7 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.height }} height_loop ;;
    ADD LR8 LR8 {{ cr.plane }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.batch }} batch_loop ;;
    HALT ;;
