{% if k <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    INC LR14 127 ; DEC LR1 1 ;;
    SET LR7 LR14 ;;
    INC LR14 1 ;;
short_batch:
    SET LR10 CR0 ;;
short_channel:
    LD.MULT R1 LR9 {{ cr.w }} ; SET LR4 LR9 ;;
    INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR12 LR8 ; SET LR13 {{ cr.in0_d1 }} ;;
short_tile:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
short_row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.full }}.L ; INC LR3 1 ; INC LR12 1 ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; DEC LR13 1 ; BEQ LR13 CR1 short_last ;;
    BEQ LR3 LR7 short_full ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; B short_row ;;
short_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; B short_tile ;;
short_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    INC LR10 1 ; ADD LR9 LR9 LR15 ;;
    BLT.S LR10 {{ cr.n }} short_channel ;;
    SET LR9 CR0 ; ADD LR8 LR8 {{ cr.batchstep }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d0 }} short_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; DEC LR1 1 ;;
batch:
    SET LR10 CR0 ;;
channel:
    SET LR11 CR0 ; SET LR12 LR8 ; SET LR13 {{ cr.in0_d1 }} ;;
tile:
    SET LR3 CR0 ;;
row:
    SET LR4 LR9 ; SET LR5 LR12 ; SET LR6 CR1 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.full }}.L ; INC LR4 1 ; INC LR5 1 ; BEQ LR6 {{ cr.kchunks }} bias ;;
    INC LR6 1 ;;
chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.kchunks }} chunk ;;
bias:
    LD.MULT R0 LR9 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; ADD LR12 LR12 {{ cr.kchunks }} ; DEC LR13 1 ; BEQ LR13 CR1 last_tile ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.mtile }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR11 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    INC LR10 1 ; ADD LR9 LR9 LR15 ;;
    BLT.S LR10 {{ cr.n }} channel ;;
    SET LR9 CR0 ; ADD LR8 LR8 {{ cr.batchstep }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d0 }} batch ;;
    HALT ;;
{% endif %}
