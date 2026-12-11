# Gather the strided view directly into the accumulator seeded by in1.
# LR10/LR11 hold the source item base and offset at the start of an
# output item; LR3/LR4 walk that cursor by the view's inner stride.
{% macro normalize(tag, base, offset) %}
{{ tag }}_normalize:
    BLT.S {{ offset }} {{ cr.width }} {{ tag }}_ready ;;
    SUB {{ offset }} {{ offset }} {{ cr.width }} ; INC {{ base }} 1 ; B {{ tag }}_normalize ;;
{{ tag }}_ready:
{% endmacro %}

{% macro group(tag, ds, count) %}
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR8 CR0 ;;
    MULT.VE LR15 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{{ tag }}_value:
    SET LR5 LR3 ; SET LR6 CR0 ;;
{{ tag }}_plane:
    BLT.S LR5 {{ cr.in0_d1 }} {{ tag }}_offset ;;
    SUB LR5 LR5 {{ cr.in0_d1 }} ; ADD LR6 LR6 {{ cr.plane_rows }} ; B {{ tag }}_plane ;;
{{ tag }}_offset:
    SET LR2 LR4 ;;
{% if in0_d1 % 128 == 0 %}
{% for bit in range((in0_d1 // 128).bit_length()) %}
{% if ((in0_d1 // 128) // (2 ** bit)) % 2 %}
    ADD LR6 LR6 LR2 ;;
{% endif %}
{% if bit + 1 < (in0_d1 // 128).bit_length() %}
    ADD LR2 LR2 LR2 ;;
{% endif %}
{% endfor %}
{% else %}
{% for bit in range(in0_d1.bit_length()) %}
{% if (in0_d1 // (2 ** bit)) % 2 %}
    ADD LR5 LR5 LR2 ;;
{% endif %}
{% if bit + 1 < in0_d1.bit_length() %}
    ADD LR2 LR2 LR2 ;;
{% endif %}
{% endfor %}
{% endif %}
{% if in0_d1 % 128 != 0 %}
    SET LR2 LR15 ;;
    ADD LR2 LR2 LR2 ;;
    ADD LR2 LR2 LR2 ;;
    ADD LR2 LR2 LR2 ;;
{{ tag }}_big_blocks:
    BLT.S LR5 LR2 {{ tag }}_blocks ;;
    SUB LR5 LR5 LR2 ; INC LR6 8 ; B {{ tag }}_big_blocks ;;
{% endif %}
{{ tag }}_blocks:
    BLT.S LR5 LR15 {{ tag }}_load ;;
    DEC LR5 128 ; INC LR6 1 ; B {{ tag }}_blocks ;;
{{ tag }}_load:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.one_lane }}.L ; ADD LR3 LR3 {{ cr.step_rows }} ; ADD LR4 LR4 {{ cr.step_lanes }} ;;
    INC LR8 1 ;;
{% if in0_d0 * in0_d1 % in0_d2 != 0 %}
    BLT.S LR4 {{ cr.width }} {{ tag }}_next ;;
    SUB LR4 LR4 {{ cr.width }} ; INC LR3 1 ;;
{{ tag }}_next:
{% endif %}
    BLT.S LR8 {{ count }} {{ tag }}_value ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    INC LR15 128 ;;
batch:
    SET LR10 CR0 ; SET LR11 LR14 ;;
    {{ normalize('batch', 'LR10', 'LR11') }}
    SET LR12 CR0 ;;
item:
    SET LR3 LR10 ; SET LR4 LR11 ;;
{% if out0_d2 > 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{ (out0_d2 - 1) // 128 }} ;;
full:
    {{ group('full', 'CR15.L', 'LR15') }}
    DEC LR13 1 ; BNE LR13 CR1 full ;;
{% endif %}
    {{ group('tail', cr.one_lane ~ '.H', cr.tail_count) }}
    ADD LR11 LR11 LR9 ; INC LR12 1 ;;
    {{ normalize('item', 'LR10', 'LR11') }}
    BLT.S LR12 LR7 item ;;
    INC LR14 1 ;;
    BLT.S LR14 LR9 batch ;;
    HALT ;;
