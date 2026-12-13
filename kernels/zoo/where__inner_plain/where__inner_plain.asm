{% set full = cr.masks ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qa = cr.qf_a ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}

{% macro gate(gain, dst) %}
    MULT.VE LR0 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} {{ dst }} ;;
{% endmacro %}

    LD.MULT R1 {{ lr.unit_row }} {{ cr.a }} ; SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 LR11 ;;
    SET LR14 CR1 ; SET LR13 CR0 ; SET LR3 {{ cr.spatial }} ;;
output_row:
    SET LR10 {{ cr.out0_d2 }} ;;
output_chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ gate(cr.gain, 'LR0') }}
    {{ gate(cr.negative_gain, 'LR14') }}

    # A nonzero predicate lights one of the two signed gates. Clamp
    # their negated sum to -1, then form the two complementary weights.
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.MAX ;;
    # Encode the weights for the operands that will consume them.
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qa }} {{ cr.gate }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qa }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 LR15 ;;

    # Gather in merge order, skipping padding at pack and plane boundaries.
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ;;
    BLT.S LR15 LR10 gather_lane ;;
    SET LR12 LR10 ;;
gather_lane:
    LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR7 1 ; DEC LR3 1 ;;
    MULT.RC.VE LR15 LR6 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR10 1 ;;
    ADDBI LRD8 1 ; DEC LR12 1 ; INC LR6 1 ;;
    BEQ LR3 CR0 input_plane_end ;;
    BEQ LR7 CR0 input_pack_end ;;
    BLT.S LR6 LR15 next_lane ;;
    INC LR5 1 ; SET LR6 CR0 ; BEQ CR0 CR0 next_lane ;;
input_plane_end:
    SET LR3 {{ cr.spatial }} ;;
input_pack_end:
    ADD LR13 LR13 LR4 ; SET LR7 LR11 ; SET LR6 CR0 ;;
    SET LR5 LR13 ;;
next_lane:
    BNE LR12 CR0 gather_lane ;;

    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qa }} ; ACC.ADD ;;
{% if out0_d2 % 128 %}
    BNE LR10 CR0 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    BEQ CR0 CR0 advance ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
advance:
    INC LR1 1 ;;
    BEQ LR1 LR2 done ;;
    BNE LR10 CR0 output_chunk ;;
    BEQ CR0 CR0 output_row ;;
done:
    HALT ;;
