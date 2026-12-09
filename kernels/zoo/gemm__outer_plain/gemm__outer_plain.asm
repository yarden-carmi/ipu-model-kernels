    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR11 {{cr.in0_d1}} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; SET LR5 LR9 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{cr.in0}} ; SET LR7 {{cr.s0_k}} ;;
dot:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR7 1 ; BEQ LR7 CR1 dot_end ;;
    ADD LR5 LR5 {{cr.stride}} ;;
    LD.MULT R0 LR5 {{cr.in0}} ; B dot ;;
dot_end:
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{cr.in1}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ; BEQ LR6 CR1 last ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR10 1 ;;
    DEC LR11 1 ; BEQ LR11 CR1 next_batch ;;
    {% if in0_d1 > 128 %}
    BLT.S LR10 LR15 row ;;
    INC LR9 1 ; SET LR10 CR0 ;;
    {% endif %}
    B row ;;
next_batch:
    ADD LR13 LR13 {{cr.batch_stride}} ; SET LR10 CR0 ; SET LR11 {{cr.in0_d1}} ;;
    SET LR9 LR13 ; DEC LR12 1 ; BNE LR12 CR1 row ;;
    HALT ;;
