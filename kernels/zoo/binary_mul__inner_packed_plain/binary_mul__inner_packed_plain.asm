{% macro transpose_step(i) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 0
    {% if i > 0 %}; ADDBI LRD14 4{% endif %}
    {% if i < 7 %}; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1{% endif %} ;;
{% endmacro %}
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
    BEQ {{ cr.height }} CR1 linear_single ;;
    BEQ {{ cr.height }} CR1 single_plane ;;
    BNE {{ cr.height }} {{ cr.full }}.H not_square128 ;;
    BEQ LR11 {{ cr.full }}.H square_plane ;;
not_square128:
    BNE LR8 CR0 transpose_test ;;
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
    INC LR8 2 ;;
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
    DEC LR1 1 ; ADD LR2 LR2 {{ cr.input_skip }} ;;
    BNE LR1 CR0 plane ;;
    HALT ;;

square_plane:
    SET LR4 CR0 ;;
square_column:
    SET LR5 LR2 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    ADDB LRD12 LR4 ;;
square_rows:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
    INC LR5 1 ; INC LR6 1 ; ADDBI LRD14 1 ;;
    BLT.S LR6 {{ cr.height }} square_rows ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 LR11 square_column ;;
    ADD LR2 LR2 {{ cr.height }} ; DEC LR1 1 ;;
    BNE LR1 CR0 square_plane ;;
    HALT ;;

single_plane:
    SET LR4 CR0 ; SET LR5 CR0 ;;
single_pair:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; ADDB LRD12 LR5 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
    INC LR5 1 ; ADDBI LRD12 1 ; ADDBI LRD14 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR5 1 ; INC LR4 2 ;;
    BLT.S LR5 {{ cr.full }}.H single_next ;;
    SET LR5 CR0 ; INC LR2 1 ;;
single_next:
    BLT.S LR4 LR11 single_pair ;;
    ADD LR2 LR2 {{ cr.input_skip }} ; DEC LR1 1 ;;
    BNE LR1 CR0 single_plane ;;
    HALT ;;

transpose_test:
    BNE {{ cr.height }} LR11 fast_plane ;;
transpose_plane:
    SET LR4 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    INC LR7 8 ; INC LR9 16 ;;
transpose_pair:
    SET LR5 LR2 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {% for i in range(8) %}{{ transpose_step(i) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; ADDBI LRD12 2 ;;
    ADDBI LRD14 -28 ;;
    BLT.S LR4 LR9 transpose_pair ;;
    ADDBI LRD12 -32 ;;
    ADD LR2 LR2 LR7 ; DEC LR1 1 ;;
    BNE LR1 CR0 transpose_plane ;;
    HALT ;;

fast_plane:
    SET LR4 CR0 ;;
fast_group:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR4 4 ;;
    INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on_inv LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; BLT.S LR4 {{ cr.height }} fast_group ;;
    DEC LR1 1 ;;
    BNE LR1 CR0 fast_plane ;;
    HALT ;;

linear_single:
    SET LR4 CR0 ; SET LR5 CR0 ;;
linear_row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR4 128 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR4 LR11 linear_row ;;
    ADD LR2 LR2 {{ cr.input_skip }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
linear_zero:
    ACTIVATE.QUANTIZE identity {{ cr.group_rows }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR5 128 ;;
    BLT.S LR5 LR11 linear_zero ;;
    DEC LR1 1 ;;
    BNE LR1 CR0 linear_single ;;
    HALT ;;
