    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR12 CR0 ; SET LR15 {{ cr.rowsteps }}.H ;;
    INC LR12 128 ;;
head:
    SET LR7 {{ cr.rows }} ; SET LR8 LR1 ;;
row:
    SET LR14 {{ cr.tiles }} ; SET LR11 CR0 ;;
tile:
    ADD LR6 LR4 LR11 ; SET LR9 {{ cr.depth }} ;;
    SET LR10 LR2 ; SET LR13 LR8 ;;
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ; BEQ LR9 CR1 finish ;;
next:
    ADD LR6 LR6 LR15 ; INC LR10 1 ; BLT.S LR10 LR12 load_vector ;;
    SET LR10 CR0 ; INC LR13 1 ; LD.MULT R0 LR13 {{ cr.in1 }} ;;
load_vector:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR1 next ;;
finish:
    BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR11 1 ; DEC LR14 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.rowsteps }}.L ; DEC LR7 1 ; BNE LR7 CR1 row ;;
    {% if k // 128 %} ADD LR1 LR1 {{ cr.headrows }} ;; {% endif %}
    {% if k % 128 %} INC LR2 {{ k % 128 }} ;; {% endif %}
    BLT.S LR2 LR12 head_advanced ;;
    DEC LR2 128 ; INC LR1 1 ;;
head_advanced:
    ADD LR4 LR4 {{ cr.headstep }} ;;
    DEC LR3 1 ; BNE LR3 CR1 head ;;
    HALT ;;
