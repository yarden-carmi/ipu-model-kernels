{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
{% if not const %}
    LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
{% endif %}
{% if in0_d2 == 1 and in0_d3 % 128 == 0 %}
plane:
    SET LR4 CR0 ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR2 1 ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ lr.chunks }} row ;;
    SET LR4 CR1 ; DEC LR3 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
padding:
    ACTIVATE.QUANTIZE identity {{ cr.zero_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ lr.skip }} padding ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR1 {{ cr.planes }} plane ;;
    HALT ;;
{% elif in0_d3 <= 32 and in0_d2 <= 4 and in0_d2 * in0_d3 <= 128 %}
plane:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {% for r in range(in0_d2) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    INC LR2 1 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {% for x in range(in0_d3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD14 7 ;;
    {% if not loop.last %}ADDBI LRD12 1 ;;{% endif %}
    {% if not (loop.last and r == in0_d2 - 1) %}ADDBI LRD14 1 ;;{% endif %}
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.planes }} plane ;;
    HALT ;;
{% else %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 128 ; INC LR10 4 ;;
general_plane:
    SET LR5 CR0 ;;
general_group:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
general_slot:
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
general_element:
    BLT.S LR5 {{ lr.in0_d2 }} general_valid ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD14 7 ;;
    B general_advance ;;
general_valid:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD14 7 ;;
general_advance:
    ADDBI LRD12 1 ; ADDBI LRD14 1 ; INC LR4 1 ;;
    INC LR8 1 ;;
    BNE LR8 LR9 general_output_ready ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
general_output_ready:
    BNE LR4 {{ lr.in0_d3 }} general_not_end ;;
    BLT.S LR5 {{ lr.in0_d2 }} general_last_input ;;
    B general_next_slot ;;
general_last_input:
    INC LR2 1 ;;
general_next_slot:
    INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR7 LR10 general_slot ;;
    BEQ LR8 CR0 general_group_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
general_group_done:
    BLT.S LR5 {{ lr.in0_d2 }} general_group ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.planes }} general_plane ;;
    HALT ;;
general_not_end:
    BNE LR13 {{ cr.src_boundary }} general_element ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    BLT.S LR5 {{ lr.in0_d2 }} general_next_input ;;
    B general_element ;;
general_next_input:
    INC LR2 1 ; B general_element ;;
{% endif %}
