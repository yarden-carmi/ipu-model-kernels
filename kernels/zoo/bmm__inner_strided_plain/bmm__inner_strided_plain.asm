{# Stream each RHS tile while selecting a scalar from the stored A row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.m }} ;;
row:
    SET LR7 {{ cr.ntiles }} ; SET LR8 LR1 ;;
tile:
    ADD LR9 LR0 LR4 ; SET LR10 LR5 ; SET LR11 {{ cr.k }} ;;
    SET LR13 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
{% if k == 2 %}
    MULT.RC.VE LR13 LR10 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ lr.astep }} ; ADD LR8 LR8 {{ cr.ntiles }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    MULT.RC.VE LR13 LR10 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.RC.VE LR13 LR10 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
next_k:
    ADD LR9 LR9 {{ lr.astep }} ; ADD LR8 LR8 {{ cr.ntiles }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    MULT.RC.VE LR13 LR10 0 LR13 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BNE LR11 CR1 next_k ;;
{% endif %}
store:
    BEQ LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; DEC LR7 1 ; SET LR8 {{ cr.ntiles }} ;;
    SUB LR8 LR8 LR7 ;;
    ADD LR8 LR1 LR8 ; BNE LR7 CR0 tile ;;
    INC LR5 1 ; BLT.S LR5 {{ cr.lanes }} m_ok ;;
    SET LR5 CR0 ; INC LR4 1 ;;
m_ok:
    DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
