    SET LR0 CR0 ; SET LR1 CR0 ;;
    SUB LR3 LR0 CR1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if in1_d1 == 1 and in1_d0 == 1 %}
    SET LR2 CR0 ; SET LR4 CR0 ;;
small_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
    SET LR5 CR0 ;;
small_pair:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    SET LR4 CR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; INC LR2 1 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.pairs }} small_pair ;;
    BLT.S LR1 {{ cr.last }} small_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
small_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    B small_loop ;;
    HALT ;;
{% elif in1_d1 % 128 == 0 and in1_d0 == 1 %}
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
channel_loop:
    SET LR2 LR14 ; SET LR13 CR0 ;;
chunk_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR5 CR0 ;;
pair_loop:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR2 LR2 {{ cr.blockstep }} ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR2 LR2 {{ cr.blockstep }} ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.pairs }} pair_loop ;;
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.chunks }} chunk_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    INC LR12 1 ; INC.MODP2 LR4 CR1 7 ;;
    BNE LR4 CR0 channel_next ;;
    INC LR14 1 ;;
channel_next:
    BLT.S LR12 {{ cr.channels }} channel_loop ;;
    HALT ;;
chunk_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    B chunk_loop ;;
{% else %}
    SET LR2 CR0 ; SET LR4 CR0 ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ;;
    BNE LR4 CR1 next_pair ;;
    B loop ;;
next_pair:
    SET LR4 CR0 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    BLT.S LR3 {{ cr.last }} loop ;;
    HALT ;;
{% endif %}
