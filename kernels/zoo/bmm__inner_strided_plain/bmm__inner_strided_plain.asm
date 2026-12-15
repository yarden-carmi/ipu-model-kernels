{% if k == 2 and n % 128 == 0 and m <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR15 CR0 ; DEC LR2 1 ;;
fast_batch:
    SET LR4 {{ cr.m }} ; SET LR5 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR9 LR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT R1 LR9 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.achunks }} ;;
fast_row:
    SET LR7 {{ cr.tiles }} ; SET LR8 LR1 ;;
fast_tile:
    SET LR9 LR8 ;;
    ADD LR9 LR9 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    MULT.RC.VE LR15 LR13 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR7 1 ; BGT.S LR7 CR1 fast_tile ;;
    INC LR5 1 ; INC LR13 1 ; DEC LR4 1 ; BGT.S LR4 CR1 fast_row ;;
    ADD LR0 LR0 {{ cr.batcha }} ; ADD LR1 LR1 {{ cr.batchb }} ; DEC LR3 1 ; BGT.S LR3 CR1 fast_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 CR0 ; SET LR6 LR0 ;;
row:
    SET LR7 {{ cr.tiles }} ; SET LR8 LR1 ;;
tile:
    SET LR9 LR6 ; SET LR10 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR15 ; ADD LR9 LR9 {{ cr.achunks }} ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR10 LR10 {{ cr.tiles }} ; DEC LR11 1 ;;
    BEQ LR11 CR0 kdone ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
kloop:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR15 ; ADD LR9 LR9 {{ cr.achunks }} ; BEQ LR11 CR1 klast ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.tiles }} ; DEC LR11 1 ; B kloop ;;
klast:
    MULT.RC.VE LR15 LR5 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
kdone:
{% if n % 128 %}
    BEQ LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; DEC LR7 1 ;;
    B tile ;;
last_tile:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; DEC LR7 1 ;;
    BGT.S LR7 CR0 tile ;;
    INC LR5 1 ; DEC LR4 1 ; BEQ LR4 CR1 batchdone ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR5 LR12 row ;;
    SET LR5 CR0 ; INC LR6 1 ; B row ;;
batchdone:
    ADD LR0 LR0 {{ cr.batcha }} ; ADD LR1 LR1 {{ cr.batchb }} ; DEC LR3 1 ; BGT.S LR3 CR1 batch ;;
    HALT ;;
{% endif %}
