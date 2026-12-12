{% set full = cr.masks ~ '.L' %}
{% set one = cr.masks ~ '.H' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set xs = (in0_d2 + 127) // 128 %}
{% set spatial = in1_d2 * in1_d3 %}
{% set packed = 28 * in1_d3 %}
{% set pitch = (packed + 127) // 128 %}
{% set plane_rows = ((in1_d2 + 27) // 28) * pitch %}

{% macro adjust(op, reg, n) %}
{% for i in range(n // 255) %}
    {{ op }} {{ reg }} 255 ;;
{% endfor %}
{% if n % 255 %}
    {{ op }} {{ reg }} {{ n % 255 }} ;;
{% endif %}
{% endmacro %}

# LR2: first column in pair; LR3: row start in the packed pair.
# LR4/LR5: batch bases in input rows / flattened logical elements.
# LR6/LR11: current column and height; LR8: destination lane.
{% macro gather(tag, gain, scratch_row=0) %}
    SET LR6 LR2 ; SET LR11 LR3 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; MULT.EE LR15 CR0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD.FIRST ;;
    BLT.S LR11 {{ cr.height }} {{ tag }}_start ;;
    SUB LR11 LR11 {{ cr.height }} ; INC LR6 1 ;;
{{ tag }}_start:
    BEQ LR6 {{ cr.width }} {{ tag }}_done ;;
    SET LR7 LR4 ; SET LR14 LR11 ; ADD LR10 LR5 LR6 ;;
{{ tag }}_seek_height:
    BEQ LR14 CR0 {{ tag }}_column ;;
{% if gain %}
    {{ adjust('INC', 'LR7', xs) }}
{% else %}
    ADD LR10 LR10 {{ cr.width }} ;;
{% endif %}
    DEC LR14 1 ; BEQ CR0 CR0 {{ tag }}_seek_height ;;
{{ tag }}_column:
{% if gain %}
    SET LR12 LR7 ; SET LR13 LR6 ;;
{{ tag }}_block:
    BLT.S LR13 LR15 {{ tag }}_lane ;;
    DEC LR13 128 ; INC LR12 1 ; BEQ CR0 CR0 {{ tag }}_block ;;
{{ tag }}_lane:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR13 {{ gain }} 0 LR0 {{ full }} {{ qx }} ; AGG.SUM.FIRST LR8 {{ one }} ;;
    INC LR8 1 ; INC LR11 1 ;;
    BEQ LR8 LR15 {{ tag }}_done ;;
    {{ adjust('INC', 'LR12', xs) }}
    BLT.S LR11 {{ cr.height }} {{ tag }}_lane ;;
{% else %}
    SET LR7 CR0 ;;
{{ tag }}_normalize:
    {{ adjust('DEC', 'LR10', spatial) }}
    BLT.S LR10 CR0 {{ tag }}_normalized ;;
    {{ adjust('INC', 'LR7', plane_rows) }}
    BEQ CR0 CR0 {{ tag }}_normalize ;;
{{ tag }}_normalized:
    {{ adjust('INC', 'LR10', spatial) }}
    SET LR12 LR7 ; SET LR13 LR10 ;;
{% if in1_d2 > 28 %}
{{ tag }}_pack:
    {{ adjust('DEC', 'LR13', packed) }}
    BLT.S LR13 CR0 {{ tag }}_pack_ready ;;
    {{ adjust('INC', 'LR12', pitch) }}
    BEQ CR0 CR0 {{ tag }}_pack ;;
{{ tag }}_pack_ready:
    {{ adjust('INC', 'LR13', packed) }}
{% endif %}
{{ tag }}_block:
    BLT.S LR13 LR15 {{ tag }}_lane ;;
    DEC LR13 128 ; INC LR12 1 ; BEQ CR0 CR0 {{ tag }}_block ;;
{{ tag }}_lane:
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.RC.VE LR15 LR13 0 LR0 {{ full }} {{ qb }} ; ACC.RESHAPE LRD8 LRD8 7 ;;
    ADDBI LRD8 1 ; INC LR11 1 ; ADD LR10 LR10 {{ cr.width }} ;;
    BEQ LR8 {{ cr.packed_end }} {{ tag }}_done ;;
    BLT.S LR11 {{ cr.height }} {{ tag }}_normalize ;;
{% endif %}
    BNE LR6 LR2 {{ tag }}_done ;;
    INC LR6 1 ; SET LR11 CR0 ; SET LR7 LR4 ;;
    BEQ LR6 {{ cr.width }} {{ tag }}_done ;;
    ADD LR10 LR5 LR6 ; BEQ CR0 CR0 {{ tag }}_column ;;
{{ tag }}_done:
{% if gain %}
    SET LR14 CR{{ scratch_row }} ;;
    ACTIVATE.QUANTIZE relu6 {{ full }} {{ qx }} {{ cr.gate }} LR14 ;;
{% endif %}
{% endmacro %}

    LD.MULT R1 {{ lr.unit_row }} {{ cr.a }} ; SET LR0 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
row:
    {{ gather('positive', cr.gain) }}
    {{ gather('negative', cr.negative_gain, 1) }}

    # Clamp -(positive + negative) at -1, then derive complementary masks.
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qx }} {{ cr.gate }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.gate }} LR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB.FIRST ; LD.MULT R0 LR14 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qx }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR15 ;;

    {{ gather('variable', none) }}
    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qx }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 128 ;;
    SET LR14 {{ cr.height }} ;;
    ADD LR14 LR14 LR14 ;;
    BLT.S LR3 LR14 row ;;
    SET LR3 CR0 ; INC LR2 2 ;;
    BLT.S LR2 {{ cr.width }} row ;;
    SET LR2 CR0 ;;
    {{ adjust('INC', 'LR4', in0_d1 * xs) }}
    # A batch consumes exactly height * width logical merge elements.
    SET LR14 CR0 ;;
{% for bit in range(30, -1, -1) %}
{% if 2 ** bit <= numel // out0_d0 %}
    ADD LR14 LR14 LR14 ;;
{% if ((numel // out0_d0) // (2 ** bit)) % 2 %}
    INC LR14 1 ;;
{% endif %}
{% endif %}
{% endfor %}
    ADD LR5 LR5 LR14 ;;
    SET LR14 CR0 ;;
    {{ adjust('INC', 'LR14', out0_d0 * ((out0_d2+1)//2) * ((2*out0_d1+127)//128)) }}
    BLT.S LR1 LR14 row ;;
    HALT ;;
