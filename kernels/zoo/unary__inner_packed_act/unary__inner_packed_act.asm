{% macro eight_pair() %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR2 LR2 {{ cr.in0_d1 }} ; INC LR6 16 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD8 0 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR2 LR2 {{ cr.in0_d1 }} ;;
{% endmacro %}
{% macro wide_segment() %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR2 LR2 {{ cr.in0_d1 }} ; ADD LR6 LR6 {{ cr.in0_d3 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR8 {{ cr.src_low }} ; SET LR9 {{ cr.src_high }} ;;
    SET LR10 LR8 ; SET LR11 LR9 ;;
    ADDBI LRD10 8 ;;
    SUB LR15 LR0 {{ cr.in0_d3 }} ; SET LR7 CR1 ;;
    INC LR7 2 ;;
batch:
    SET LR3 CR0 ;;
channel:
    ADD LR2 LR13 LR3 ; SET LR4 CR0 ;;
    SUB LR2 LR2 {{ cr.in0_d1 }} ;;
    BEQ {{ cr.in0_d3 }} {{ cr.eight }} narrow ;;
    BEQ {{ cr.segment_last }} CR1 wide64 ;;
    BEQ {{ cr.segment_last }} LR7 wide32 ;;
wide16:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR6 LR15 ;;
{% for i in range(8) %}{{ wide_segment() }}{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.row_last }} wide16 ;;
    BEQ CR0 CR0 next_channel ;;
wide32:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR6 LR15 ;;
{% for i in range(4) %}{{ wide_segment() }}{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.row_last }} wide32 ;;
    BEQ CR0 CR0 next_channel ;;
wide64:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR6 LR15 ;;
{% for i in range(2) %}{{ wide_segment() }}{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.row_last }} wide64 ;;
    BEQ CR0 CR0 next_channel ;;
narrow:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR6 LR15 ;;
    SUB LR6 LR6 {{ cr.in0_d3 }} ;;
{% for i in range(4) %}{{ eight_pair() }}{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.row_last }} narrow ;;
next_channel:
    INC LR3 1 ; BLT.S LR3 {{ cr.in0_d1 }} channel_check ;;
    BEQ CR0 CR0 batch_end ;;
channel_check:
    BLT.S LR3 {{ cr.in0_d1 }} channel ;;
batch_end:
    ADD LR13 LR13 {{ cr.batch_rows }} ; INC LR12 1 ; BLT.S LR12 LR14 batch ;;
    HALT ;;
