    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
row:
{% if out0_d1 % (128 // out0_d0) %}
    SET LR13 CR0 ;;
    INC LR13 {{ (128 // out0_d0) * out0_d0 }} ; BNE LR15 LR12 full_row ;;
    SET LR13 CR0 ;;
    INC LR13 {{ (out0_d1 % (128 // out0_d0)) * out0_d0 }} ;;
full_row:
{% else %}
    SET LR13 CR0 ;;
    INC LR13 {{ (128 // out0_d0) * out0_d0 }} ;;
{% endif %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
element:
    ADD LR11 LR4 LR5 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 1 ; INC LR10 1 ;;
    ADDBI LRD2 1 ;;
    ADD LR4 LR4 {{ cr.blocks }} ; BLT.S LR6 {{ cr.dim2 }} source_ready ;;
    SET LR6 CR0 ; SET LR4 CR0 ; INC LR7 1 ;;
    ADD LR1 LR1 {{ cr.dim0 }} ; INC LR14 1 ; BLT.S LR7 {{ cr.dim1 }} check_pack ;;
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR8 1 ;;
    SET LR1 LR8 ; B source_ready ;;
check_pack:
    BLT.S LR14 {{ cr.pack }} source_ready ;;
    INC LR5 1 ; SET LR1 LR8 ; SET LR14 CR0 ;;
source_ready:
    BLT.S LR10 LR13 element ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if out0_d1 % (128 // out0_d0) %}
    BEQ LR15 LR12 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
stored:
    INC LR15 1 ;;
    BGE.S LR12 LR15 group_ready ;;
    SET LR15 CR0 ;;
group_ready:
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.rows }} row ;;
    HALT ;;
