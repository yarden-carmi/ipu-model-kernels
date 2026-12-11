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
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    BNE LR8 CR0 fast_plane ;;
plane:
    SET LR4 CR0 ;;
group:
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR9 LR3 ;;
row:
    SET LR5 CR0 ; SET LR8 CR0 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    INC LR2 1 ;;
element:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    ADDB LRD12 LR5 ; ADDB LRD14 LR6 ;;
    BNE LR10 CR0 identity ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; B moved ;;
identity:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
moved:
    INC LR5 1 ; INC LR6 1 ; INC LR8 1 ;;
    BLT.S LR6 {{ cr.full }}.H no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR6 CR0 ;;
no_store:
    BGE.S LR8 LR11 end_row ;;
    BLT.S LR5 {{ cr.full }}.H element ;;
    SET LR5 CR0 ; B chunk ;;
end_row:
    INC LR4 1 ; INC LR7 1 ;;
    BGE.S LR4 {{ cr.height }} end_group ;;
    SET LR8 CR0 ;;
    INC LR8 4 ;;
    BLT.S LR7 LR8 row ;;
end_group:
    BEQ LR6 CR0 skip_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
skip_store:
    ADD LR8 LR9 {{ cr.group_rows }} ;;
    BGE.S LR3 LR8 group_done ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
zero_padding:
    ACTIVATE.QUANTIZE identity {{ cr.group_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR8 zero_padding ;;
group_done:
    BLT.S LR4 {{ cr.height }} group ;;
    DEC LR1 1 ;;
    BNE LR1 CR0 plane ;;
    HALT ;;

fast_plane:
    SET LR4 CR0 ;;
fast_group:
    {% for row in range(4) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    INC LR2 1 ; SET LR14 LR12 ; SET LR15 LR13 ;;
    {% if row %}ADDBI LRD14 {{ row * 32 }} ;;{% endif %}
    {% for block in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 0 ;;
    {% if not loop.last %}ADDBI LRD12 8 ; ADDBI LRD14 8 ;;{% endif %}
    {% endfor %}
    {% for block in range(3) %}ADDBI LRD12 -8 ;;{% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 4 ;;
    BLT.S LR4 {{ cr.height }} fast_group ;;
    DEC LR1 1 ;;
    BNE LR1 CR0 fast_plane ;;
    HALT ;;
