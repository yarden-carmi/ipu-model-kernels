    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ; SET LR15 CR0 ; DEC LR1 1 ;;
batch:
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
channel:
    ADD LR0 LR12 LR13 ; SET LR5 CR0 ;;
row:
{% if out0_d3 <= 32 %}
    SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
{% for x in range(out0_d3) %}
    MULT.RC.VE LR3 LR6 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR0 LR0 {{ cr.blocks }} {% if x > 0 %}; ADDBI LRD10 1{% endif %} {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
    SET LR4 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
pixel:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR6 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR0 LR0 {{ cr.blocks }} ;;
    INC LR4 1 ; INC LR7 1 ; ADDBI LRD10 1 ;;
    BEQ LR7 {{ cr.lanes128 }} store_full ;;
    BLT.S LR4 {{ cr.width }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    B row_done ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    BLT.S LR4 {{ cr.width }} pixel ;;
row_done:
{% endif %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.height }} row ;;
    INC LR14 1 ; INC LR6 1 ; ADDBI LRD8 1 ;;
    BEQ LR6 {{ cr.lanes128 }} next_block ;;
    BLT.S LR14 {{ cr.channels }} channel ;;
    B batch_done ;;
next_block:
    INC LR13 1 ; INC LR2 1 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    BLT.S LR14 {{ cr.channels }} channel ;;
    B batch_end ;;
batch_done:
    INC LR2 1 ;;
batch_end:
    ADD LR12 LR12 {{ cr.batchstep }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
