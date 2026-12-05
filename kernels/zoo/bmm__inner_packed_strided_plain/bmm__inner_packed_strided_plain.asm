{# Extract each head's contiguous K slice into aligned rows. #}
    SET LR0 CR0 ;;
    SET LR15 {{ cr.groupsheads }}.L ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.packed }} ;;
    MULT.EE LR0 {{ cr.scale_zero }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.packed }} LR14 ;;
{% macro store_packed() %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
    ADDBI LRD10 127 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR12 ;;
    INC LR12 1 ;;
{% endmacro %}
pack_group:
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR7 {{ cr.groupsheads }}.L ;;
    SUB LR7 LR7 LR15 ;;
    BEQ LR7 CR0 pack_group_ready ;;
pack_group_offset:
    ADD LR1 LR1 {{ cr.strides }}.H ; DEC LR7 1 ; BNE LR7 CR1 pack_group_offset ;;
pack_group_ready:
    SET LR2 {{ cr.offsetstep }}.L ; SET LR3 {{ cr.groupsheads }}.H ;;
pack_head:
    SET LR4 LR13 ;;
pack_column:
    SET LR5 LR1 ; SET LR6 LR2 ;;
normalize:
    BLT.S LR6 LR14 normalized ;;
    DEC LR6 128 ; INC LR5 1 ; B normalize ;;
normalized:
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.EE LR6 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    SET LR7 LR3 ;;
pack_parity:
    BLT.S LR7 CR1 pack_even ;;
    BEQ LR7 CR1 pack_odd ;;
    DEC LR7 2 ; B pack_parity ;;
pack_odd:
    SET LR7 {{ cr.km }}.L ;;
    ADDB LRD10 LR7 ;;
pack_even:
    SET LR7 {{ cr.km }}.L ;;
pack_extract:
    MULT.EE LR6 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
    DEC LR7 1 ; BEQ LR7 CR1 extracted ;;
    ADDBI LRD10 1 ; INC LR6 1 ;;
    BLT.S LR6 LR14 pack_extract ;;
    {{ store_packed() }}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR6 LR3 ;;
restore_parity:
    BLT.S LR6 CR1 restore_even ;;
    BEQ LR6 CR1 restore_odd ;;
    DEC LR6 2 ; B restore_parity ;;
restore_odd:
    SET LR6 {{ cr.km }}.L ; B restore_offset ;;
restore_even:
    SET LR6 CR0 ;;
restore_offset:
    ADD LR6 LR6 {{ cr.km }}.L ;;
    SUB LR6 LR6 LR7 ;;
    ADDB LRD10 LR6 ;;
    SET LR6 CR0 ;;
    MULT.EE LR6 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; B pack_extract ;;
extracted:
    {{ store_packed() }}
    ADD LR1 LR1 {{ cr.strides }}.L ; DEC LR4 1 ; BNE LR4 CR1 pack_column ;;
    SUB LR1 LR1 {{ cr.strides }}.H ; ADD LR2 LR2 {{ cr.km }}.L ; DEC LR3 1 ; BNE LR3 CR1 pack_head ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 {{ cr.groupsheads }}.L ;;
    SUB LR7 LR7 LR15 ;;
    BEQ LR7 CR0 compute_group ;;
compute_group_offset:
    ADD LR3 LR3 {{ cr.offsetstep }}.H ; SET LR8 {{ cr.groupsheads }}.H ; SET LR9 CR0 ;;
compute_half_heads:
    DEC LR8 2 ; INC LR9 1 ;;
    BNE LR8 CR0 compute_half_heads ;;
    SET LR8 LR9 ;;
compute_group_rows:
    ADD LR1 LR1 {{ cr.km }}.H ; DEC LR8 1 ; BNE LR8 CR1 compute_group_rows ;;
    DEC LR7 1 ; BNE LR7 CR1 compute_group_offset ;;
compute_group:
    SET LR4 {{ cr.groupsheads }}.H ;;
compute_head:
    SET LR10 {{ cr.offsetstep }}.L ; SET LR11 {{ cr.groupsheads }}.H ;;
    SUB LR11 LR11 LR4 ;;
    BEQ LR11 CR0 head_offset_ready ;;
head_offset_loop:
    ADD LR10 LR10 {{ cr.km }}.L ; DEC LR11 1 ; BNE LR11 CR1 head_offset_loop ;;
head_offset_ready:
    BLT.S LR10 LR14 head_offset_normalized ;;
    DEC LR10 128 ; B head_offset_ready ;;
head_offset_normalized:
    ADD LR10 LR10 {{ cr.km }}.L ;;
    BLE.S LR10 LR14 head_no_cross ;;
    SET LR10 CR1 ; B head_cross_ready ;;
head_no_cross:
    SET LR10 CR0 ;;
head_cross_ready:
    SET LR11 CR0 ; SET LR12 {{ cr.groupsheads }}.H ;;
head_half:
    DEC LR12 2 ; INC LR11 1 ;;
    BNE LR12 CR0 head_half ;;
    SET LR5 {{ cr.km }}.H ; SET LR6 LR1 ;;
compute_row:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR7 LR2 ; SET LR8 LR13 ;;
tile:
    SET LR9 CR0 ;;
column:
    LD.MULT R0 LR7 {{ cr.packed }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.H ; INC LR7 1 ; BEQ LR10 CR0 column_single ;;
    LD.MULT R0 LR7 {{ cr.packed }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.widths }}.H ; INC LR7 1 ;;
column_single:
    INC LR9 1 ; DEC LR8 1 ; BEQ LR8 CR1 store_tail ;;
    BLT.S LR9 LR14 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outwidth }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    ADD LR6 LR6 LR11 ; DEC LR5 1 ; BNE LR5 CR1 compute_row ;;
    SET LR7 LR4 ;;
head_parity:
    BLT.S LR7 CR1 head_even ;;
    BEQ LR7 CR1 head_odd ;;
    DEC LR7 2 ; B head_parity ;;
head_odd:
    INC LR1 1 ;;
head_even:
    ADD LR2 LR2 LR13 ; BEQ LR10 CR0 head_next ;;
    ADD LR2 LR2 LR13 ;;
head_next:
    DEC LR4 1 ; BNE LR4 CR1 compute_head ;;
    DEC LR15 1 ; BNE LR15 CR1 pack_group ;;
    HALT ;;
