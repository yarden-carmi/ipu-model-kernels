    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.geometry }}.H ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.rowsteps }}.H ; INC LR14 128 ;;
pack_head:
    SET LR4 LR1 ; SET LR5 {{ cr.cols }} ; SET LR10 LR2 ;;
pack_row:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR6 ;;
    INC LR6 1 ; ADD LR4 LR4 LR15 ; ADD LR10 LR10 {{ cr.geometry }}.L ;;
    BLT.S LR10 LR14 pack_next ;;
    DEC LR10 128 ; INC LR4 1 ;;
pack_next:
    DEC LR5 1 ; BNE LR5 CR1 pack_row ;;
    ADD LR2 LR2 {{ cr.dotds }}.H ; DEC LR3 1 ; BEQ LR3 CR1 pack_done ;;
    BLT.S LR2 LR14 pack_head ;;
    DEC LR2 128 ; INC LR1 1 ; B pack_head ;;
pack_done:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.geometry }}.H ;;
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR15 CR1 ;;
    INC LR15 1 ; SET LR5 LR14 ;;
    DEC LR5 1 ;;
compute_head:
    SET LR7 LR1 ; SET LR8 {{ cr.rows }} ; SUB LR13 LR0 CR1 ;;
compute_row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR10 LR6 ; SET LR11 {{ cr.cols }} ;;
tile:
    SUB LR12 LR5 LR13 ;;
    BLT.S LR12 LR11 ready ;;
    SET LR12 LR11 ;;
ready:
    LD.MULT R0 LR10 {{ cr.packed }} ; SUB LR11 LR11 LR12 ; BEQ LR12 CR1 last_dot ;;
{% macro dot() %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dotds }}.L ; INC LR10 1 ; INC LR13 1 ;
{% endmacro %}
dot_loop:
    {{ dot() }} DEC LR12 1 ; LD.MULT R0 LR10 {{ cr.packed }} ; BNE LR12 LR15 dot_loop ;;
last_dot:
    {{ dot() }} ;;
    BEQ LR13 LR5 full_tile ;;
tile_done:
    BNE LR11 CR0 tile ;;
    ADD LR7 LR7 {{ cr.rowsteps }}.L ; DEC LR8 1 ; BNE LR8 CR1 compute_row ;;
    SUB LR12 LR0 CR1 ; SET LR11 {{ cr.padding }}.L ;;
    BEQ LR13 LR12 check_pad ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
check_pad:
    BEQ LR11 CR0 next_head ;;
pad_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.padding }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; DEC LR11 1 ;;
    INC LR9 1 ; BNE LR11 CR0 pad_row ;;
next_head:
    ADD LR6 LR6 {{ cr.cols }} ; ADD LR2 LR2 {{ cr.dotds }}.H ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR2 LR14 compute_head ;;
    DEC LR2 128 ; INC LR1 1 ; B compute_head ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; SUB LR13 LR0 CR1 ; B tile_done ;;
done:
    HALT ;;
