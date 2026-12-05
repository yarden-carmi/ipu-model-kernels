    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR12 128 ;;
row_start:
    SET LR5 CR0 ; SET LR6 LR7 ; SET LR11 CR0 ;;
divide:
    BLT.S LR6 {{ cr.in0_d2 }} element ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; ADD LR5 LR5 {{ cr.blocks }} ; B divide ;;
element:
    SET LR4 LR6 ; SET LR10 LR5 ;;
{% if in0_d2 <= 256 %}
    BLT.S LR4 LR12 load ;;
    SUB LR4 LR4 LR12 ; INC LR10 1 ;;
{% else %}
lane_divide:
    BLT.S LR4 LR12 load ;;
    SUB LR4 LR4 LR12 ; INC LR10 1 ; B lane_divide ;;
{% endif %}
load:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR11 1 ; INC LR13 1 ;;
    BLT.S LR13 LR12 no_store ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; SET LR13 CR0 ; SET LR2 CR0 ;;
    INC LR9 1 ; SET LR3 CR0 ; B check_row ;;
no_store:
    ADDBI LRD2 1 ;;
check_row:
    BGE.S LR11 {{ cr.in0_d2 }} next_row ;;
    ADD LR5 LR5 {{ cr.row_step }} ; ADD LR6 LR6 {{ cr.lane_step }} ;;
    BLT.S LR6 {{ cr.in0_d2 }} element ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; ADD LR5 LR5 {{ cr.blocks }} ; B element ;;
next_row:
    INC LR8 1 ; ADD LR7 LR7 {{ cr.in0_d0 }} ;;
    BLT.S LR8 {{ cr.in0_d1 }} row_start ;;
    SET LR8 CR0 ; INC LR14 1 ;;
    SET LR7 LR14 ;;
    BLT.S LR14 {{ cr.in0_d0 }} row_start ;;
    HALT ;;
