    SET LR0 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR2 CR0 ;;
    SET LR3 CR0 ;;
plane:
    SET LR4 CR0 ;;
pair:
    SET LR5 LR4 ; SET LR8 CR0 ;;
normalize:
    BLT.S LR5 {{ cr.full }}.H normalized ;;
    SUB LR5 LR5 {{ cr.full }}.H ; INC LR8 1 ; B normalize ;;
normalized:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    ADD LR9 LR2 LR8 ;;
output_row:
    SET LR10 CR0 ;;
element:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; ADDB LRD12 LR5 ;;
    INC LR14 32 ;;
    BNE LR11 LR14 scaled ;;
    SET LR14 CR0 ;;
    ADDB LRD14 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; B multiplied ;;
scaled:
    SET LR14 CR0 ;;
    ADDB LRD14 LR10 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
multiplied:
    INC LR10 1 ; INC LR7 1 ;;
    ADD LR9 LR9 {{ cr.chunks }} ;;
    BLT.S LR7 {{ cr.height }} check_row ;;
    BNE LR6 CR0 store_tail ;;
    INC LR6 1 ;;
    SET LR7 CR0 ; INC LR5 1 ; ADD LR9 LR2 LR8 ;;
check_row:
    BLT.S LR10 {{ cr.full }}.H element ;;
    B store_full ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR4 2 ;;
    BLT.S LR4 LR11 next_pair ;;
    ADD LR2 LR2 {{ cr.plane_rows }} ; DEC LR1 1 ;;
    BNE LR1 CR0 plane ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B output_row ;;
next_pair:
    B pair ;;
