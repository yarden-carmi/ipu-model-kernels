{# Stream RHS rows while broadcasting successive lanes of the query row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR13 CR0 ; SET LR12 CR0 ;;
    INC LR12 127 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 LR0 ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR7 LR1 ;;
tile:
    SET LR8 LR5 ; SET LR9 LR7 ; SET LR10 {{ cr.k }} ;;
    SET LR11 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; DEC LR11 1 ;;
    MULT.RC.VE LR13 LR11 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; ADD LR9 LR9 {{ cr.astep }} ; DEC LR10 1 ; BEQ LR10 CR1 store ;;
loop:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ;;
    MULT.RC.VE LR13 LR11 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; ADD LR9 LR9 {{ cr.astep }} ; DEC LR10 1 ; BEQ LR10 CR1 store ;;
    BLT.S LR11 LR12 loop ;;
    SET LR11 CR0 ; INC LR8 1 ;;
    DEC LR11 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; B loop ;;
store:
    {% if n % 128 == 0 %}{% set ds = cr.width ~ '.L' %}{% else %}{% set ds = cr.width ~ '.H' %}{% endif %}
    {% if n > 128 and n % 128 != 0 %}BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B tile_stored ;;
last_tile:{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
tile_stored:
    INC LR2 1 ; INC LR7 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    ADD LR5 LR5 {{ cr.kchunks }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
