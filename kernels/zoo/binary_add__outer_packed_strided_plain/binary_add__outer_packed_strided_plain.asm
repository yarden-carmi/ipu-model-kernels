// Traverse the strided view in storage order, gathering into output lanes.
    INC LR15 128 ;;
row:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; INC LR6 1 ; INC LR11 1 ; INC LR1 {{ (in0_d0 * in0_d1 + 127) // 128 }} ;;
    ADDBI LRD4 1 ; BLT.S LR6 {{ cr.width }} gathered ;;
    SET LR6 CR0 ; INC LR7 1 ; INC LR12 {{ in0_d0 }} ;;
    BLT.S LR7 {{ cr.height }} check_slot ;;
    SET LR7 CR0 ; SET LR14 CR0 ; INC LR8 1 ;;
    SET LR12 LR8 ; B set_slot ;;
check_slot:
    BLT.S LR12 LR15 set_slot ;;
    DEC LR12 128 ; INC LR14 1 ;;
set_slot:
    SET LR1 LR14 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    ADDB LRD2 LR12 ;;
gathered:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if (out0_d0 * out0_d1) % 128 %}
    BEQ LR13 {{ cr.lastblock }} partial_check ;;
    {% endif %}
    BLT.S LR11 LR15 gather ;;
    B add_full ;;
    {% if (out0_d0 * out0_d1) % 128 %}
partial_check:
    BLT.S LR11 {{ cr.tailcount }} gather ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; B next ;;
    {% endif %}
add_full:
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
next:
    INC LR9 1 ; INC LR10 1 ; INC LR13 1 ;;
    BEQ LR9 {{ cr.rows }} finish ;;
    BLT.S LR13 {{ cr.blocks }} row ;;
    SET LR13 CR0 ; INC LR10 {{ ((in1_d1 + 63) // 64) * ((in1_d0 * 64 + 127) // 128) - ((out0_d0 * out0_d1 + 127) // 128) }} ; B row ;;
finish:
    HALT ;;
