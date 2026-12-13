{% set full = cr.masks ~ '.L' %}
{% set one = cr.masks ~ '.H' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set packed = 28 * in1_d3 %}
{% set pitch = (packed + 127) // 128 %}

{% macro adjust(op, reg, n) %}
{% for i in range(n // 255) %}
    {{ op }} {{ reg }} 255 ;;
{% endfor %}
{% if n % 255 %}
    {{ op }} {{ reg }} {{ n % 255 }} ;;
{% endif %}
{% endmacro %}

{% macro gather_gate(tag, gain, dst, advance) %}
    SET LR8 CR0 ; SET LR9 LR2 ; SET LR12 LR4 ;
    MULT.EE LR15 CR0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
{{ tag }}_seek:
    BLT.S LR12 LR15 {{ tag }}_ready ;;
    DEC LR12 128 ; BEQ CR0 CR0 {{ tag }}_seek ;;
{{ tag }}_ready:
    SET LR14 LR4 ;;
{{ tag }}_lane:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR12 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; AGG.SUM.FIRST LR8 {{ one }} ;;
    INC LR8 1 ; INC LR12 1 ; INC LR14 1 ;;
    BEQ LR14 {{ cr.width }} {{ tag }}_item ;;
    BNE LR12 LR15 {{ tag }}_next ;;
    INC LR9 1 ; SET LR12 CR0 ; BEQ CR0 CR0 {{ tag }}_next ;;
{{ tag }}_item:
    INC LR9 1 ; SET LR12 CR0 ; SET LR14 CR0 ;;
{{ tag }}_next:
    BEQ LR8 LR15 {{ tag }}_done ;;
    BLT.S LR8 LR11 {{ tag }}_lane ;;
{{ tag }}_done:
{% if advance %}
    SET LR2 LR9 ; SET LR4 LR14 ;;
    SET LR14 CR1 ;;
{% endif %}
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} {{ dst }} ;;
{% endmacro %}

    LD.MULT R1 {{ lr.unit_row }} {{ cr.a }} ; SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 {{ cr.spatial }} ;;
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR3 LR14 ;;
    SET LR10 CR0 ;;
    {{ adjust('INC', 'LR10', packed) }}
group:
{% if out0_d0 > 1 %}
    BNE LR3 CR0 group_ready ;;
{% for bit in range(30, -1, -1) %}
{% if 2 ** bit <= out0_d1 * out0_d2 %}
    ADD LR3 LR3 LR3 ;;
{% if ((out0_d1 * out0_d2) // (2 ** bit)) % 2 %}
    INC LR3 1 ;;
{% endif %}
{% endif %}
{% endfor %}
group_ready:
{% endif %}
    SET LR11 {{ cr.group }} ;;
    BLT.S LR11 LR3 row ;;
    SET LR11 LR3 ;;
row:
    {{ gather_gate('positive', cr.gain, 'LR0', false) }}
    {{ gather_gate('negative', cr.negative_gain, 'LR14', true) }}

    # A nonzero predicate lights one of the two signed gates. Clamp
    # their negated sum to -1, then form the two complementary weights.
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ; SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 LR15 ;;

    # Gather from the merge view in logical order. The two pack digits
    # count down to a pack boundary or the end of the current plane.
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ;;
    BLT.S LR15 LR11 lane ;;
    SET LR12 LR11 ;;
lane:
    LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR7 1 ; DEC LR10 1 ;;
    MULT.RC.VE LR15 LR6 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR11 1 ; DEC LR3 1 ;;
    ADDBI LRD8 1 ; DEC LR12 1 ; INC LR6 1 ;;
    BEQ LR7 CR0 plane_end ;;
    BEQ LR10 CR0 pack_end ;;
    BLT.S LR6 LR15 next_lane ;;
    INC LR5 1 ; SET LR6 CR0 ; BEQ CR0 CR0 next_lane ;;
plane_end:
    SET LR7 {{ cr.spatial }} ;;
pack_end:
    {{ adjust('INC', 'LR13', pitch) }}
    SET LR5 LR13 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    {{ adjust('INC', 'LR10', packed) }}
next_lane:
    BNE LR12 CR0 lane ;;

    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BNE LR11 CR0 row ;;
{% if out0_d0 > 1 %}
    SET LR14 CR0 ;;
{% set total = out0_d0 * ((out0_d1 + 223) // 224) * ((224 * out0_d2 + 127) // 128) %}
{% for bit in range(30, -1, -1) %}
{% if 2 ** bit <= total %}
    ADD LR14 LR14 LR14 ;;
{% if (total // (2 ** bit)) % 2 %}
    INC LR14 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    BLT.S LR1 LR14 group ;;
{% else %}
    BNE LR3 CR0 group ;;
{% endif %}
    HALT ;;
