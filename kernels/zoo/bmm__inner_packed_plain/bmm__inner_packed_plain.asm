    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; SET LR15 CR0 ;;
    INC LR15 126 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 LR0 ; SET LR6 CR0 ;;
row:
    SET LR7 LR1 ; SET LR8 {{ cr.tiles }} ;;
tile:
    SET LR9 LR5 ; SET LR10 LR7 ; SET LR11 LR6 ;;
    SET LR12 {{ cr.k }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR14 ;;
    {% if k <= 128 %}
    DEC LR12 1 ;;
inner_short:
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR14 ; INC LR11 1 ; ADD LR10 LR10 {{ cr.tiles }} ; DEC LR12 1 ; BNE LR12 CR1 inner_short ;;
    {% else %}
inner:
    BEQ LR12 CR1 final_product ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR14 ; INC LR11 1 ; ADD LR10 LR10 {{ cr.tiles }} ; DEC LR12 1 ; BLT.S LR11 LR15 inner ;;
    SET LR11 CR0 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    DEC LR11 1 ; B inner ;;
    {% endif %}
final_product:
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
store:
    BEQ LR8 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR7 1 ; DEC LR8 1 ;;
    INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; DEC LR4 1 ;;
    INC LR2 1 ;;
    {% if out0_d1 == m and out0_d2 == b and m > 1 %}
    ADD LR2 LR2 {{ cr.osteps }}.L ;;
    {% endif %}
    {% if k // 128 %} INC LR5 {{ k // 128 }} ;; {% endif %}
    {% if k % 128 %} INC LR6 {{ k % 128 }} ;; {% endif %}
    BLT.S LR6 LR13 row_ready ;;
    DEC LR6 128 ; INC LR5 1 ;;
row_ready:
    BNE LR4 CR0 row ;;
    {% if out0_d1 == m and out0_d2 == b and m > 1 %}
    SUB LR2 LR2 {{ cr.osteps }}.H ;;
    {% endif %}
    ADD LR0 LR0 {{ cr.astep }} ; ADD LR1 LR1 {{ cr.bstep }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
