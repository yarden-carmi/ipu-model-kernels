{# Each output row gathers the dot products for one column across batches. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
column:
    SET LR3 CR0 ; SET LR4 LR1 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR6 LR3 ; SET LR7 LR4 ; SET LR8 {{ cr.achunks }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR9 {% if k <= 128 %}{{ cr.ktail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {% if k <= 128 %}{{ cr.ktail }}{% else %}{{ cr.full }}{% endif %}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 chunks_done ;;
chunks:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BEQ LR8 CR1 last_chunk ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; B chunks ;;
last_chunk:
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.ktail }}.L ;;
chunks_done:
    ADD LR3 LR3 {{ cr.ahead }} ; ADD LR4 LR4 {{ cr.bbatch }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.groups }} batch ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.achunks }} ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.n }} column ;;
    HALT ;;
