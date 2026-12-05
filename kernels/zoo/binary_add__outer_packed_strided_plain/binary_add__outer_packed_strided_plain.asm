    INC LR13 128 ;;
row:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR12 LR13 ;;
    DEC LR12 1 ;;
{% if (out0_d0 * out0_d1) % 128 != 0 %}
    SET LR12 LR14 ;;
    INC LR12 1 ;;
    BNE LR12 {{ cr.blocks }} full_gather ;;
    SET LR12 {{ cr.valid }} ;;
    DEC LR12 1 ;;
    B gather ;;
full_gather:
    SET LR12 LR13 ;;
    DEC LR12 1 ;;
{% endif %}
gather:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.stride }} ;;
    ADDBI LRD2 1 ; BLT.S LR6 {{ cr.depth }} next ;;
    SET LR6 CR0 ; INC LR7 1 ; ADD LR5 LR5 {{ cr.dim0 }} ;;
    BLT.S LR7 {{ cr.dim1 }} check_lane ;;
    SET LR7 CR0 ; INC LR8 1 ; SET LR9 CR0 ;;
    SET LR5 LR8 ; B reset_row ;;
check_lane:
    BLT.S LR5 LR13 reset_row ;;
    SET LR5 LR8 ; INC LR9 1 ;;
reset_row:
    SET LR4 LR9 ;;
next:
    INC LR11 1 ; BLT.S LR11 LR12 gather ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if (out0_d0 * out0_d1) % 128 != 0 %}
    SET LR12 LR14 ;;
    INC LR12 1 ;;
    BNE LR12 {{ cr.blocks }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; B stored ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored:
    INC LR10 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.blocks }} row ;;
    SET LR14 CR0 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.depth }} row ;;
    HALT ;;
