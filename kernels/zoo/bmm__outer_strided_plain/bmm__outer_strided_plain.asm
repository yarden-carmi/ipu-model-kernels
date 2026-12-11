{# Each query value is a row scalar; reduce its product into the query lane. #}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
head_loop:
    SET LR15 CR0 ; SET LR14 LR7 ;;
column_loop:
    SET LR9 LR3 ; SET LR13 CR0 ; SET LR6 CR0 ;;
tile_loop:
    SET LR2 CR0 ;;
query_loop:
    SET LR10 LR14 ; SET LR12 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsone }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.dsone }}.L ; INC LR9 1 ; DEC LR11 1 ;;
    INC.MODP2 LR12 CR1 7 ; BEQ LR11 CR0 query_done ;;
inner:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; BNE LR12 CR0 same_row ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in1 }} ;;
same_row:
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsone }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.dsone }}.L ; INC LR9 1 ; DEC LR11 1 ;;
    INC.MODP2 LR12 CR1 7 ; BNE LR11 CR0 inner ;;
query_done:
    INC LR2 1 ; INC LR6 1 ;;
    BEQ LR6 {{ cr.m }} tail ;;
    SET LR1 CR0 ;; INC LR1 128 ;;
    BNE LR2 LR1 query_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile_loop ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    INC LR15 1 ; ADD LR14 LR14 LR4 ; BNE LR15 {{ cr.lastcol }}.L column_loop ;;
    SET LR3 LR9 ; ADD LR8 LR8 {{ cr.k }} ;;
normalize:
    SET LR11 CR0 ;; INC LR11 128 ;;
    BLT.S LR8 LR11 next_head ;;
    DEC LR8 128 ; INC LR7 1 ; B normalize ;;
next_head:
    BNE LR5 {{ cr.endout }} head_loop ;;
    HALT ;;
