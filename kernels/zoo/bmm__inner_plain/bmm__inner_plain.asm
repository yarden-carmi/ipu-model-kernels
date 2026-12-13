    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR11 {{ cr.groups }} ; SET LR9 CR0 ;;
batch:
    SET LR10 LR13 ;;
row:
    SET LR1 CR0 ;;
tile:
    SET LR5 CR0 ;;
column:
    SET LR6 LR3 ; SET LR7 LR4 ; SET LR8 {{ cr.achunks }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR9 {% if k <= 128 %}{{ cr.ktail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {% if k <= 128 %}{{ cr.ktail }}{% else %}{{ cr.full }}{% endif %}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
{% if k > 128 %}
    BEQ LR8 CR0 chunks_done ;;
chunks:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BEQ LR8 CR1 last_chunk ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; B chunks ;;
last_chunk:
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.ktail }}.L ;;
{% endif %}
chunks_done:
    INC LR5 1 ; INC LR1 1 ; ADD LR4 LR4 {{ cr.achunks }} ;;
    BEQ LR1 {{ cr.n }} store_tail ;;
    BLT.S LR5 {{ cr.lanes }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR3 {{ cr.achunks }} ; DEC LR10 1 ;;
    INC LR2 1 ; SUB LR4 LR4 {{ cr.bbatch }} ; BNE LR10 CR0 row ;;
    ADD LR4 LR4 {{ cr.bbatch }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
