{# The packed query row and each key row both hold contiguous features. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; DEC LR2 1 ; SET LR14 CR0 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 LR0 ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR7 LR1 ;;
tile:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR14 ;;
{% if n > 1 %}
column:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.width }}.L ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR14 ; ADD LR7 LR7 {{ cr.bstride }} ; INC LR8 1 ; BLT.S LR8 {{ lr.tilelimit }} column ;;
{% endif %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.width }}.L ; INC LR8 1 ; ADD LR7 LR7 {{ cr.bstride }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    ADD LR5 LR5 {{ cr.arow }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
