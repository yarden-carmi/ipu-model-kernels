{% macro reduce(op) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ op }}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
fast_y:
    SET LR4 CR0 ; SET LR5 LR1 ; ADD LR6 LR1 {{ cr.in0_d3 }} ;;
    DEC LR5 1 ; DEC LR6 1 ;;
fast_x:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {{ reduce('.FIRST') }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {{ reduce('') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    {{ reduce('') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    {{ reduce('') }} ; ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.pooled }} LR2 ; INC LR4 1 ;;
    INC LR2 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} fast_x ;;
    ADD LR1 LR1 {{ cr.vertical_step }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d2 }} fast_y ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} fast_batch ;;
    B transpose_init ;;
fast_batch:
    SET LR3 CR0 ; ADD LR7 LR7 LR15 ; SET LR1 LR7 ; B fast_y ;;
transpose_init:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR14 {{ out0_d1 }} ;;
    INC LR15 {{ 128 // out0_d2 }} ;;
transpose_channel:
    SET LR11 CR0 ; SET LR12 CR0 ;;
transpose_batch:
    SET LR6 CR0 ;;
transpose_group:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
transpose_item:
    ADD LR13 LR12 LR6 ; SET LR9 CR0 ;;
transpose_y:
    LD.MULT.CYCLIC LR13 {{ cr.pooled }} LR4 ;;
    MULT.RC.VE LR4 CR1 0 LR4 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR13 LR13 {{ cr.out0_d3 }} ; INC LR9 1 ;;
    ADDBI LRD2 1 ; BLT.S LR9 {{ cr.out0_d2 }} transpose_y ;;
    INC LR6 1 ; INC LR8 1 ;;
    BGE.S LR6 {{ cr.out0_d3 }} transpose_last ;;
    BLT.S LR8 LR15 transpose_item ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_pack }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B transpose_group ;;
transpose_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_pack }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR11 1 ; ADD LR12 LR12 {{ cr.pooled_batch }} ;;
    BLT.S LR11 {{ cr.out0_d0 }} transpose_batch ;;
    ADDBI LRD0 1 ; INC LR10 1 ;;
    BLT.S LR10 LR14 transpose_channel ;;
    HALT ;;
