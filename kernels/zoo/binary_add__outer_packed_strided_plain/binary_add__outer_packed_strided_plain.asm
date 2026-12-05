// Gather the strided view in storage-flat order, then add the matching row.
    INC LR10 128 ; INC LR15 {{ [128, out0_d0 * out0_d1] | min }} ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
element:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR6 1 ; INC LR13 1 ;;
    BEQ LR6 {{ cr.d2 }} end_storage_row ;;
{% if in0_d1 < 128 %}
    INC LR4 {{ in0_d1 }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pack }} advance_done ;;
    SET LR12 CR0 ; DEC LR4 128 ; INC LR5 {{ (in0_d1 + 127) // 128 }} ; B advance_done ;;
{% else %}
    INC LR5 {{ (in0_d1 + 127) // 128 }} ; B advance_done ;;
{% endif %}
end_storage_row:
    SET LR6 CR0 ; SET LR12 CR0 ; INC LR7 1 ;;
    INC LR14 1 ; BLT.S LR7 {{ cr.d1 }} same_batch ;;
    SET LR7 CR0 ; SET LR14 CR0 ; SET LR11 CR0 ;;
    ADD LR8 LR8 {{ cr.batch_rows }} ; B source_reset ;;
same_batch:
    BLT.S LR14 LR10 source_reset ;;
    SET LR14 CR0 ; INC LR11 1 ;;
source_reset:
    SET LR4 LR14 ; ADD LR5 LR8 LR11 ;;
advance_done:
    BEQ LR13 LR15 finish_row ;;
    ADDBI LRD2 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B element ;;
finish_row:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.rows }} row ;;
    HALT ;;
