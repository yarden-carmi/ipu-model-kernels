    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR12 {{ cr.batches }} ; DEC LR5 1 ;;
batch:
    SET LR8 CR0 ; SET LR11 LR15 ; SET LR14 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR13 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR7 {{ cr.kcount }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BEQ LR7 CR1 inner_last ;;
inner:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.pitch }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR7 CR1 inner ;;
inner_last:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR14 1 ; INC LR11 {{ in0_d0 }} ; DEC LR10 1 ; BEQ LR10 CR1 next_batch ;;
    BLT.S LR14 {{ cr.pack }} within_group ;;
    INC LR13 {{ (64 * in0_d0 + 127) // 128 }} ; SET LR11 LR15 ; SET LR14 CR0 ;;
    SET LR8 LR13 ; B row ;;
within_group:
{% if in0_d0 > 2 %}
    BLT.S LR11 {{ cr.lanes }} row ;;
    DEC LR11 128 ; INC LR8 1 ;;
{% endif %}
    B row ;;
next_batch:
    INC LR15 1 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
