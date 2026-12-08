{% if in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR2 LR2 CR1 ; SET LR3 CR0 ;;
batch_single:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    SET LR4 CR0 ;;
single_loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.spec }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.spatial }} single_loop ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.batch }} batch_single ;;
    HALT ;;
{% elif (in0_d1 + 127) // 128 <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
    SUB LR6 LR6 CR1 ;;
batch_unrolled:
    SET LR4 CR0 ;;
spatial_unrolled:
{% for b in range((in0_d1 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.spec }}.{{ 'H' if b == (in0_d1 + 127) // 128 - 1 else 'L' }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.{{ 'H' if b == (in0_d1 + 127) // 128 - 1 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endfor %}
    SUB LR1 LR1 {{ cr.blocks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.spatial }} spatial_unrolled ;;
    ADD LR1 LR1 {{ cr.blocks }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.batch }} batch_unrolled ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
    SUB LR6 LR6 CR1 ;;
batch:
    SET LR4 CR0 ;;
spatial_loop:
    SET LR5 CR0 ;;
block_loop:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 1 ; INC LR1 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.blocks }} last_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    B after_store ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
after_store:
    BLT.S LR5 {{ cr.blocks }} block_loop ;;
    SUB LR1 LR1 {{ cr.blocks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.spatial }} spatial_loop ;;
    ADD LR1 LR1 {{ cr.blocks }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.batch }} batch ;;
    HALT ;;
{% endif %}
