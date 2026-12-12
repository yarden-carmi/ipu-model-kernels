{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set partial = (in1_d2 % 28) * in1_d3 %}
{% set pitch = (28 * in1_d3 + 127) // 128 %}
{% macro stores(dst, act, qf, tag) %}
    BEQ LR8 LR10 {{ tag }}_tail ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qf }}.L {{ dst }} LR2 ; BEQ CR0 CR0 {{ tag }}_done ;;
{{ tag }}_tail:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ qf }}.L {{ dst }} LR2 ;;
{{ tag }}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; LD.MULT R1 LR0 {{ cr.a }} ;;
row:
    # Keep the positive-gain predicate and form its exact complement.
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR9 {{ cr.gain }} 0 LR9 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR9 ;;
    MULT.EE LR15 CR1 0 LR9 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.gate }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR9 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ qb }} {{ cr.gate }} LR9 ;;
    MULT.EE LR15 CR1 0 LR9 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.gate }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR9 {{ full }} {{ qb }} ; ACC.SUB ;;
    {{ stores(cr.out0, act_out0 | default('identity'), cr.qf_out0, 'pred') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.predicate }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ cr.predicate }} LR15 ; SET LR0 CR0 ; SET LR1 CR0 ;;

    # Multiply each stored b lane by the complement before placing it in
    # the output accumulator. No intermediate row changes its scale.
    SET LR7 LR15 ; BEQ LR8 LR10 short_row ;;
    BEQ CR0 CR0 gather_init ;;
short_row:
    SET LR7 LR14 ;;
gather_init:
    MULT.EE LR9 CR0 0 LR9 {{ full }} {{ qb }} ; ACC.ADD.FIRST ;;
gather_lane:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.RC.VE LR9 LR4 0 LR9 {{ full }} {{ qb }} ; ACC.RESHAPE LRD0 LRD0 7 ; DEC LR7 1 ;;
    INC LR4 1 ; INC LR5 1 {% if partial %}; INC LR6 1{% endif %} ;;
{% if partial %}
    BEQ LR6 LR13 end_spatial ;;
{% endif %}
    BEQ LR5 LR12 end_pack ;;
    BNE LR4 LR15 next_lane ;;
    SET LR4 CR0 ; INC LR3 1 ; BEQ CR0 CR0 next_lane ;;
{% if partial %}
end_spatial:
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR4 CR0 ; INC LR3 {{ pitch - ((partial - 1) // 128) }} ; BEQ CR0 CR0 next_lane ;;
{% endif %}
end_pack:
    SET LR5 CR0 ; SET LR4 CR0 ; INC LR3 1 ;;
next_lane:
    ADDBI LRD0 1 ; BNE LR7 CR0 gather_lane ;;
    SET LR1 LR2 ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR15 R0 0 LR9 {{ full }} {{ qb }} ; ACC.ADD ;;
    {{ stores(cr.out1, act_out1 | default('identity'), cr.qf_out1, 'selected') }}
    INC LR2 1 ; BEQ LR8 LR10 next_group ;;
    INC LR8 1 ; BEQ CR0 CR0 more ;;
next_group:
    SET LR8 CR0 ;;
more:
    BLT.S LR2 LR11 row ;;
    HALT ;;
