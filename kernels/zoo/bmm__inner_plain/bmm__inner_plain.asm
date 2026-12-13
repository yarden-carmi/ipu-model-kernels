{# Dot products of the contiguous K rows, accumulated into batch lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR12 CR0 ;;
group:
    SET LR4 {{ cr.m }} ; SET LR6 LR0 ;;
row:
    SET LR5 {{ cr.n }} ; SET LR7 LR1 ;;
column:
    SET LR14 LR6 ; SET LR15 LR7 ; SET LR13 {{ cr.astep }} ;;
{% if k <= 128 and out0_d1 <= 32 %}
    SET LR8 CR0 ;;
    {% for i in range(out0_d1) %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotwidth }}.H ; ADD LR14 LR14 {{ cr.abatch }} ; ADD LR15 LR15 {{ cr.bbatch }} ;;
    {% if not loop.last %}INC LR8 1 ;;{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B column_done ;;
{% else %}
tile:
    SET LR8 CR0 ;;
batch:
    SET LR9 LR14 ; SET LR10 LR15 ; SET LR11 {{ cr.kchunks }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;; LD.MULT R0 LR10 {{ cr.in1 }} ;;
    DEC LR11 1 ; BEQ LR11 CR1 first_last ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotwidth }}.L ; INC LR9 1 ; INC LR10 1 ;;
more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;; LD.MULT R0 LR10 {{ cr.in1 }} ;;
    DEC LR11 1 ; BEQ LR11 CR1 more_last ;;
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.dotwidth }}.L ; INC LR9 1 ; INC LR10 1 ; B more ;;
more_last:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.dotwidth }}.H ; B batch_done ;;
first_last:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dotwidth }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotwidth }}.H ;;
batch_done:
    ADD LR14 LR14 {{ cr.abatch }} ; ADD LR15 LR15 {{ cr.bbatch }} ; INC LR8 1 ;;
    DEC LR13 1 ; BEQ LR13 CR1 last_tile ;;
    SET LR11 CR0 ;; INC LR11 128 ;; BLT.S LR8 LR11 batch ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;; INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;; INC LR2 1 ;;
{% endif %}
column_done:
    ADD LR7 LR7 {{ cr.kchunks }} ; DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR6 LR6 {{ cr.kchunks }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    SET LR13 {{ cr.astep }} ;;
advance_group:
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR13 1 ; BNE LR13 CR1 advance_group ;;
    DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
