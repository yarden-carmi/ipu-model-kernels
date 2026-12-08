    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ;;
{% if in0_d3 <= 128 %}
    DEC LR2 1 ;;
{% endif %}
channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    SET LR6 CR0 ;;
{% if in0_d3 <= 128 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% if in0_d2 > 1 %}
height_stream:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 LR12 height_stream ;;
{% endif %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
height:
    SET LR7 CR0 ;;
{% if in0_d3 > 128 %}
chunk:
    BGE.S LR7 LR13 last_chunk ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; INC LR7 1 ; B chunk ;;
last_chunk:
{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 LR15 height ;;
{% endif %}
    INC LR5 1 ; INC LR3 1 ;;
    BLT.S LR5 LR14 next_channel ;;
    SET LR5 CR0 ; INC LR4 1 ;;
next_channel:
    BLT.S LR3 {{ cr.channels_end }} channel ;;
    HALT ;;
