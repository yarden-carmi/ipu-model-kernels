{# Dot products along K, collecting a column's rows in the accumulator. #}
{% if k == 128 and m <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR14 CR0 ;;
fast_batch:
    SET LR4 {{ cr.n }} ;;
fast_column:
    SET LR7 LR0 ; SET LR8 CR0 ; SET LR6 {{ cr.m }} ;;
    DEC LR8 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR14 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; BEQ LR6 CR0 fast_last ;;
fast_row:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ; INC LR8 1 ; INC LR7 1 ; DEC LR6 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; BGT.S LR6 CR1 fast_row ;;
fast_last:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ;;
    INC LR2 1 ; BNE LR4 CR0 fast_column ;;
    ADD LR0 LR7 CR1 ; DEC LR3 1 ; BNE LR3 CR1 fast_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR4 {{ cr.n }} ; SET LR5 LR0 ;;
column:
    SET LR6 {{ cr.m }} ; SET LR7 LR5 ; SET LR8 CR0 ;;
row:
    SET LR9 {{ cr.chunks }} ; SET LR10 LR7 ; SET LR11 LR1 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ; DEC LR9 1 ; INC LR10 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds }}.L ; INC LR11 1 ; BEQ LR9 CR0 dot_done ;;
chunk:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR14 ; DEC LR9 1 ; INC LR10 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.ds }}.H ; INC LR11 1 ; BNE LR9 CR0 chunk ;;
dot_done:
    ADD LR7 LR7 {{ cr.chunks }} ; INC LR8 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 last_row ;;
    BLT.S LR8 LR15 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR8 CR0 ;;
    INC LR2 1 ; B row ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ;;
    NOP ;;
    INC LR2 1 ; BNE LR4 CR0 column ;;
    SET LR0 LR7 ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
{% endif %}
