{% set full = cr.masks ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}

{% macro predicate() %}
    # Starter's sign-independent nonzero test, local to the output row.
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.gate }} LR15 ;;
    LD.MULT R0 LR8 {{ cr.gate }} ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 {{ cr.spatial }} ; SET LR14 {{ lr.blocks }} ;;
    SET LR8 CR1 ;;
    SET LR15 CR0 ; LD.MULT R1 {{ lr.unit_row }} {{ cr.a }} ;;
    INC LR15 128 ;;
row:
    {{ predicate() }}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR5 LR15 ; DEC LR14 1 ;;
    BNE LR14 CR0 count_ready ;;
    SET LR5 {{ lr.tail }} ;;
count_ready:
    MULT.EE LR15 CR0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
lane:
    # Like the starter's merge gather, place the selected source lane
    # directly in the accumulator. Stream the flattened view, skipping
    # only the padding at the end of each stored spatial plane.
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD6 LRD6 7 ; DEC LR4 1 ;;
    INC LR3 1 ;;
    DEC LR5 1 ; ADDBI LRD6 1 ;;
    BEQ LR4 CR0 plane_end ;;
    BNE LR3 LR15 lane_done ;;
    BEQ CR0 CR0 next_source_row ;;
plane_end:
    SET LR4 {{ cr.spatial }} ;;
next_source_row:
    SET LR3 CR0 ; INC LR2 1 ;;
    BEQ LR5 CR0 gathered ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
lane_done:
    BNE LR5 CR0 lane ;;
gathered:
    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ;;
    BEQ LR14 CR0 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BEQ CR0 CR0 row ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR14 {{ lr.blocks }} ;;
    BLT.S LR1 {{ lr.unit_row }} row ;;
    HALT ;;
