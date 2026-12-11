{# Construct the scalar used by the original kernel, then gather the
   transposed output directly from the packed input. #}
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
    SET LR1 CR0 ; SET LR2 CR0 ;;
plane:
    SET LR3 CR0 ; SET LR5 LR1 ; SET LR6 CR0 ;;
group:
    SET LR7 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
column:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    ADDB LRD12 LR7 ;;
gather:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; INC LR7 1 ; INC LR4 1 ;;
    ADDBI LRD12 1 ; BNE LR7 {{ cr.full }}.H no_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
no_full_store:
    BEQ LR4 {{ cr.height }} column_done ;;
    ADD LR9 LR9 {{ cr.width }} ;;
    INC.MODP2 LR11 CR1 2 ; BNE LR11 CR0 normalize ;;
    ADD LR9 LR9 {{ cr.packed_pad }}.L ;;
normalize:
    BLT.S LR9 {{ cr.full }}.H gather ;;
    SUB LR9 LR9 {{ cr.full }}.H ; INC LR8 1 ; B normalize ;;
column_done:
    INC LR3 1 ; INC LR6 1 ;;
    BNE LR6 {{ cr.full }}.H x_ready ;;
    SET LR6 CR0 ; INC LR5 1 ;;
x_ready:
    BEQ LR3 {{ cr.width }} end_group ;;
    SET LR4 CR0 ; INC.MODP2 LR15 CR1 1 ;;
    BNE LR15 CR0 column ;;
end_group:
    BEQ LR7 CR0 group_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_pad }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
group_done:
    BLT.S LR3 {{ cr.width }} group ;;
    ADD LR1 LR1 {{ cr.packed_plane }} ; DEC LR14 1 ;;
    BNE LR14 CR0 plane ;;
    HALT ;;
