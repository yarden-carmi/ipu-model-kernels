{# Dot products consume a query head and each key row in place. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 {{ cr.b }} ; SET LR4 CR0 ; SET LR3 CR0 ;;
head:
    SET LR8 {{ cr.m }} ; SET LR11 LR1 ;;
query:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR2 LR10 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    DEC LR7 1 ;;
columns:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR7 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ; BLT.S LR7 {{ cr.steps }}.L columns ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    ADD LR10 LR10 {{ cr.tile_step }} ;;
    BLT.S LR10 {{ cr.n }} tile ;;
{% if n == 32 %}
    ADD LR3 LR3 {{ cr.k }} ; DEC LR8 1 ;;
    BLT.S LR3 {{ cr.full }} no_wrap ;;
    DEC LR3 128 ; INC LR11 1 ;;
no_wrap:
{% else %}
    ADD LR11 LR11 {{ cr.steps }}.H ; DEC LR8 1 ;;
{% endif %}
    BNE LR8 CR0 query ;;
{% if n == 32 %}
    ADD LR2 LR2 {{ cr.n }} ; SET LR1 LR11 ; DEC LR6 1 ;;
{% else %}
    ADD LR2 LR2 {{ cr.n }} ; ADD LR3 LR3 {{ cr.k }} ; DEC LR6 1 ;;
    BLT.S LR3 {{ cr.full }} next_head ;;
    DEC LR3 128 ; INC LR1 1 ;;
next_head:
{% endif %}
    BNE LR6 CR0 head ;;
    HALT ;;
