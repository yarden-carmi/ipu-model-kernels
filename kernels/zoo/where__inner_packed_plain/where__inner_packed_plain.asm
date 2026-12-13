{% set full = cr.masks ~ '.L' %}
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

{% macro count(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(31, -1, -1) %}
{% if n >= 2 ** (bit + 1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endif %}
{% if n // (2 ** bit) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}

{% macro gate(gain, dst) %}
    MULT.VE LR0 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} {{ dst }} ;;
{% endmacro %}

    LD.MULT R1 {{ lr.unit_row }} {{ cr.a }} ; SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 {{ cr.spatial }} ;;
    SET LR14 CR1 ; SET LR4 CR0 ;;
    SET LR10 CR0 ;;
    {{ adjust('INC', 'LR10', packed) }}
{% set label = 'group' %}
{% set full_groups = out0_d1 // 256 %}
{% set tail_elements = out0_d1 % 256 * out0_d2 %}
batch:
    {{ count('LR3', full_groups) }}
group:
    ADD LR4 LR4 {{ cr.group_rows }} ;;
{% if tail_elements %}
{% if full_groups %}
    BNE LR3 CR0 group_full ;;
{% endif %}
    {{ count('LR11', tail_elements) }}
{% if full_groups %}
    BEQ CR0 CR0 group_row ;;
{% endif %}
{% endif %}
{% if full_groups %}
group_full:
    SET LR11 {{ cr.group_rows }} ;;
{% for _ in range(7) %}
    ADD LR11 LR11 LR11 ;;
{% endfor %}
{% endif %}
{{ label }}_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ gate(cr.gain, 'LR0') }}
    {{ gate(cr.negative_gain, 'LR14') }}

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
    BLT.S LR15 LR11 {{ label }}_lane ;;
    SET LR12 LR11 ;;
{{ label }}_lane:
    LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR7 1 ; DEC LR10 1 ;;
    MULT.RC.VE LR15 LR6 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ; DEC LR11 1 ;;
    ADDBI LRD8 1 ; DEC LR12 1 ; INC LR6 1 ;;
    BEQ LR7 CR0 {{ label }}_plane_end ;;
    BEQ LR10 CR0 {{ label }}_pack_end ;;
    BLT.S LR6 LR15 {{ label }}_next_lane ;;
    INC LR5 1 ; SET LR6 CR0 ; BEQ CR0 CR0 {{ label }}_next_lane ;;
{{ label }}_plane_end:
    SET LR7 {{ cr.spatial }} ;;
{{ label }}_pack_end:
    {{ adjust('INC', 'LR13', pitch) }}
    SET LR5 LR13 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    {{ adjust('INC', 'LR10', packed) }}
{{ label }}_next_lane:
    BNE LR12 CR0 {{ label }}_lane ;;

    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ;;
{% if tail_elements % 128 %}
    BNE LR3 CR0 store_full ;;
    BNE LR11 CR0 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BEQ CR0 CR0 group_padding ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BNE LR11 CR0 {{ label }}_row ;;
group_padding:
    BEQ LR1 LR4 {{ label }}_end ;;
{{ label }}_pad:
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 LR4 {{ label }}_pad ;;
{{ label }}_end:
    BEQ LR1 LR2 done ;;
    BEQ LR3 CR0 batch ;;
    DEC LR3 1 ;;
{% if tail_elements %}
    BEQ CR0 CR0 group ;;
{% else %}
    BNE LR3 CR0 group ;;
    BEQ CR0 CR0 batch ;;
{% endif %}
done:
    HALT ;;
