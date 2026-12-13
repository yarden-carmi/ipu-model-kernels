{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
{% endfor %}
    SET LR14 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BNE LR8 CR1 packed_plane ;;
wide_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ;;
    BNE LR2 LR9 wide_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR2 CR0 ;;
    INC LR0 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 wide_loop ;;
    HALT ;;
wide_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; DEC LR3 1 ;;
    BNE LR3 CR0 wide_loop ;;
    HALT ;;
packed_plane:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
packed_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR14 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    INC LR1 1 ;;
    SET LR10 LR15 ; SET LR11 LR15 ; SET LR12 LR15 ;;
    SET LR13 LR15 ; ADDBI LRD10 4 ;;
    ADDBI LRD12 4 ;;
    SET LR10 LR15 ; SET LR12 LR15 ;;
    ADDB LRD12 LR4 ; SET LR9 {{ cr.width_last }} ;;
    SUB LR9 LR9 CR1 ;;
    DEC LR9 6 ;;
    BLT.S LR9 CR0 packed_remainder ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 0 ; INC LR6 8 ; DEC LR9 8 ;;
    BLT.S LR9 LR6 packed_remainder ;;
packed_eight:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 0 ; ADDBI LRD10 8 ; ADDBI LRD12 8 ; INC LR6 8 ; BLT.S LR6 LR9 packed_eight ;;
packed_remainder:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; ADDB LRD10 LR6 ;;
    ADDB LRD12 LR6 ;;
    ADDB LRD12 LR4 ; BLT.S {{ cr.width_last }} LR6 packed_row_done ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; BEQ LR6 {{ cr.width_last }} packed_row_done ;;
packed_lane:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 7 ; ADDBI LRD10 1 ; ADDBI LRD12 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.width_last }} packed_lane ;;
packed_row_done:
    INC LR4 1 ; INC LR3 1 ; INC LR5 1 ;;
    ADD LR4 LR4 {{ cr.width_last }} ;;
    BEQ LR3 {{ cr.height }} packed_end_plane ;;
    BNE LR5 LR8 packed_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.row_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR0 1 ; B packed_row ;;
packed_end_plane:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 packed_plane ;;
    HALT ;;
