    SET LR0 CR0 ; SET LR1 CR0 ;;
    SUB LR3 LR0 CR1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if in1_d1 == 1 and in1_d0 == 1 %}
    SET LR2 CR0 ; SET LR4 CR0 ;;
small_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    INC LR4 1 ;;
    BNE LR4 CR1 small_next ;;
    B small_loop ;;
small_next:
    SET LR4 CR0 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    BLT.S LR3 {{ cr.last }} small_loop ;;
    HALT ;;
{% elif in1_d1 % 128 == 0 and in1_d0 == 1 %}
    SET LR2 CR0 ; SET LR5 CR0 ;;
    DEC LR5 64 ;;
pair_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    SET LR8 {{ cr.src0 }} ; SET LR9 {{ cr.src1 }} ; SET LR10 {{ cr.dst0 }} ;;
    SET LR11 {{ cr.dst1 }} ;;
{% for i in range(8) %}
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0{% if not loop.first %} ; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    BLT.S LR3 {{ cr.last }} pair_loop ;;
    HALT ;;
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
