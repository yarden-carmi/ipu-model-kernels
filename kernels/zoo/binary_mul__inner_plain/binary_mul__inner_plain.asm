    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR2 LR2 CR1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
batch_loop:
    SET LR4 CR0 ;;
height_loop:
    SET LR5 CR0 ; SET LR6 LR11 ; SET LR7 CR0 ;;
channel_loop:
{% if in0_d3 <= 128 %}
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR7 0 LR3 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ; INC LR5 1 ;;
    INC LR7 1 ;;
{% else %}
    LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR8 CR0 ;;
chunk_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR7 0 LR3 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR0 1 ;;
    BEQ LR8 {{ cr.chunks }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B chunk_loop ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR5 1 ; INC LR7 1 ;;
{% endif %}
    BLT.S LR5 {{ cr.channels }} channel_next ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.height }} height_loop ;;
    ADD LR11 LR11 {{ cr.blocks }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.batch }} batch_loop ;;
    HALT ;;
channel_next:
{% if in0_d1 > 128 %}
    {% if in0_d1 > 128 %}
    BLT.S LR7 {{ cr.lanes }} channel_loop ;;
    SET LR7 CR0 ; INC LR6 1 ; B channel_loop ;;
    {% endif %}
{% else %}
    B channel_loop ;;
{% endif %}
