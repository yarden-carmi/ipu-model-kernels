    INC LR12 128 ; INC LR10 127 ;;
batch:
    SET LR14 CR0 ; SET LR6 CR0 ; SET LR7 LR11 ;;
row:
    SET LR5 LR7 ; SET LR8 CR0 ;;
chunk:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
element:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; ADD LR5 LR5 {{ cr.blocks }} ; INC LR8 1 ; BEQ LR13 LR10 full ;;
{% if in0_d2 % 128 == 0 %}
    ADDBI LRD2 1 ; INC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B element ;;
{% else %}
    BGE.S LR8 {{ cr.width }} store_tail ;;
    ADDBI LRD2 1 ; INC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B element ;;
{% endif %}
full:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; BLT.S LR8 {{ cr.width }} chunk ;;
    B next_row ;;
store_tail:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
next_row:
    INC LR14 1 ; INC LR6 1 ;;
    BLT.S LR14 {{ cr.rows }} check_wrap ;;
    INC LR15 1 ; ADD LR11 LR11 {{ cr.batch_stride }} ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
check_wrap:
    BLT.S LR6 LR12 row ;;
    SET LR6 CR0 ; INC LR7 1 ; B row ;;
