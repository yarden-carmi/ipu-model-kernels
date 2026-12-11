{% if broadcast == 'col' and in0_d0 == 1 and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; DEC LR2 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
fast_loop:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailchannels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    BGE.S LR0 LR15 fast_end ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
    BLT.S LR0 LR15 fast_loop ;;
fast_end:
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; DEC LR2 1 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
spatial_loop:
    SET LR4 CR0 ;;
{% if broadcast == 'row' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    INC LR1 1 ;;
{% else %}
    SET LR1 LR6 ;;
{% endif %}
block_loop:
{% if broadcast == 'col' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    INC LR1 1 ;;
{% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
{% if broadcast == 'col' %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    INC LR4 1 ;;
    BGE.S LR4 {{ cr.blocks }} last_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ;;
    BLT.S LR4 {{ cr.blocks }} block_loop ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailchannels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ;;
{% if in0_d0 > 1 %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.spatial }} same_batch ;;
    SET LR5 CR0 ;;
{% if broadcast == 'col' and in1_d0 > 1 %}
    ADD LR6 LR6 {{ cr.blocks }} ;;
{% elif broadcast == 'row' and in1_d0 == 1 %}
    SET LR1 CR0 ;;
{% endif %}
same_batch:
{% endif %}
    BLT.S LR0 LR15 spatial_loop ;;
    HALT ;;
{% endif %}
