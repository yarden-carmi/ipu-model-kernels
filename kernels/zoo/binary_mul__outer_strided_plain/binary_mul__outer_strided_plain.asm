    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; BLT.S LR4 {{ cr.scalar_last }} scale_loop ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR0 CR0 ;;
batch:
    SET LR2 LR1 ; SET LR10 CR0 ;;
head:
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR6 LR2 ;;
row:
    SET LR12 CR0 ; SET LR13 CR0 ;;
slot:
    SET LR5 CR0 ; SET LR2 LR6 ; SET LR4 LR11 ;;
    INC.MODP2 LR4 CR0 7 ;;
column:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR4 0 LR14 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR5 1 ;;
    ADDBI LRD12 1 ; BLT.S LR5 {{ cr.looplimit }} column ;;
    INC LR11 1 ;;
    {% if out0_d2 % 2 %}
    BEQ LR11 {{ cr.last }} store_row ;;
    {% endif %}
    SET LR4 LR11 ;;
    INC.MODP2 LR4 CR0 1 ;;
    BNE LR4 CR0 slot ;;
store_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BGE.S LR11 {{ cr.last }} head_done ;;
    {% if out0_d2 > 128 %}
    SET LR4 LR11 ;;
    INC.MODP2 LR4 CR0 7 ;;
    BNE LR4 CR0 same_chunk ;;
    INC LR6 1 ;;
same_chunk:
    {% endif %}
    B row ;;
head_done:
    ADD LR6 LR6 LR7 ; INC LR10 1 ;;
    SET LR2 LR6 ; BLT.S LR10 LR8 head ;;
    ADD LR1 LR1 {{ cr.skip }} ; INC LR0 1 ;;
    BLT.S LR0 LR15 batch ;;
    HALT ;;
