{# Generate the model scalar, then transpose directly while multiplying. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    BNE LR11 CR0 coeff_one ;;
    BNE LR10 CR0 coeff_eighth ;;
    MULT.VE LR0 {{ cr.scale_a }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale_b }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B coeff_store ;;
coeff_one:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B coeff_store ;;
coeff_eighth:
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
coeff_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
outer_n:
    SET LR4 CR0 ; SET LR11 CR0 ;;
outer_w:
    SET LR5 CR0 ; SET LR8 LR1 ;;
outer_c:
    SET LR9 CR0 ; SET LR10 LR8 ;;
tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR2 CR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR10 LR10 {{ cr.width_chunks }} ; INC LR9 1 ;;
    INC.MODP2 LR2 CR1 7 ; BEQ LR9 LR7 store_tail ;;
gather:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD12 7
    ; ADDBI LRD12 1 ; ADD LR10 LR10 {{ cr.width_chunks }} ; INC LR9 1 ;;
    INC.MODP2 LR2 CR1 7 ; BEQ LR9 LR7 store_tail ;;
    BNE LR2 CR0 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    ADD LR8 LR8 LR15 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.channels }} outer_c ;;
    INC LR4 1 ; INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_chunk ;;
    INC LR1 1 ;;
same_chunk:
    BLT.S LR4 LR6 outer_w ;;
    SUB LR1 LR8 {{ cr.width_chunks }} ; INC LR0 1 ;;
    INC LR1 1 ;;
    BLT.S LR0 {{ cr.batch }} outer_n ;;
    HALT ;;
