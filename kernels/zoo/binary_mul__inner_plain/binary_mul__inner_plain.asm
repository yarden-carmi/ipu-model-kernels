{% if out0_d3 <= 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
fast_channel:
    SET LR5 LR6 ; SET LR1 CR0 ; SET LR7 {{ cr.offset32 }} ;;
fast_pixel:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; DEC LR7 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; ADD LR5 LR5 {{ cr.tokens }} ; BNE LR7 CR0 fast_pixel ;;
    INC LR6 1 ;;
{% if in0_d0 > 1 %}
    ADD LR10 LR9 {{ cr.tokens }} ;;
    BNE LR6 LR10 fast_next ;;
    ADD LR9 LR9 {{ cr.heads }} ; SET LR6 LR9 ;;
fast_next:
{% endif %}
    BLT.S LR2 {{ cr.rows }} fast_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ;;
channel:
    SET LR5 LR6 ; SET LR1 CR0 ; SET LR7 {{ cr.offset32 }} ;;
pixel:
    SET LR8 {{ cr.width }} ;;
chunk:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; DEC LR8 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    BEQ LR8 CR0 last_chunk ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR5 1 ;;
    BEQ LR0 CR0 chunk ;;
last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    DEC LR7 1 ;;
    BNE LR7 CR0 pixel ;;
    ADD LR6 LR6 {{ cr.width }} ;;
{% if in0_d0 > 1 %}
    ADD LR10 LR9 {{ cr.tokens }} ;;
    BNE LR6 LR10 next_channel ;;
    ADD LR9 LR9 {{ cr.heads }} ; SET LR6 LR9 ;;
next_channel:
{% endif %}
    BLT.S LR2 {{ cr.rows }} channel ;;
    HALT ;;
{% endif %}
