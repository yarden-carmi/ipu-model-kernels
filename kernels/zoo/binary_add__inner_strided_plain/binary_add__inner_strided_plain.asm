# Seed each packed output row with in1; gather the strided in0 view
# directly into its destination accumulator lanes.
{% macro normalize(tag, base, offset) %}
{% set carries = (in0_d0 + in0_d2 - 1) // in0_d2 %}
{% if carries <= 4 %}
{% for k in range(carries) %}
    BLT.S {{ offset }} {{ cr.width }} {{ tag }}_ready ;;
    SUB {{ offset }} {{ offset }} {{ cr.width }} ; ADD {{ base }} {{ base }} {{ cr.source_blocks }} ;;
{% endfor %}
{% else %}
{{ tag }}_normalize:
    BLT.S {{ offset }} {{ cr.width }} {{ tag }}_ready ;;
    SUB {{ offset }} {{ offset }} {{ cr.width }} ; ADD {{ base }} {{ base }} {{ cr.source_blocks }} ; B {{ tag }}_normalize ;;
{% endif %}
{{ tag }}_ready:
{% endmacro %}

{% macro row(tag, ds, count) %}
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR8 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{{ tag }}_value:
    SET LR6 LR3 ; SET LR5 LR4 ;;
{% if in0_d2 > 128 %}
{{ tag }}_blocks:
    BLT.S LR5 LR2 {{ tag }}_load ;;
    DEC LR5 128 ; INC LR6 1 {% if in0_d2 > 256 %}; B {{ tag }}_blocks {% endif %};;
{{ tag }}_load:
{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.one_lane }}.L ; DEC LR7 1 ; ADD LR3 LR3 {{ cr.step_rows }} ; ADD LR4 LR4 {{ cr.step_lanes }} ;;
    INC LR8 1 ; BEQ LR7 CR0 {{ tag }}_item ;;
{% if in0_d0 * in0_d1 % in0_d2 != 0 %}
    BLT.S LR4 {{ cr.width }} {{ tag }}_next ;;
    SUB LR4 LR4 {{ cr.width }} ; ADD LR3 LR3 {{ cr.source_blocks }} ; B {{ tag }}_next ;;
{% else %}
    B {{ tag }}_next ;;
{% endif %}
{{ tag }}_item:
    ADD LR11 LR11 {{ cr.in0_d0 }} ;;
    {{ normalize(tag, 'LR10', 'LR11') }}
    SET LR3 LR10 ; SET LR4 LR11 ; SET LR7 {{ cr.width }} ;;
{{ tag }}_next:
    BLT.S LR8 {{ count }} {{ tag }}_value ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

{% macro group(tag, values, tail) %}
{% if values // 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{ values // 128 }} ;;
{{ tag }}_full:
    {{ row(tag ~ '_full', 'CR15.L', 'LR2') }}
    DEC LR13 1 ;;
    BNE LR13 CR0 {{ tag }}_full ;;
{% endif %}
{% if values % 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{ values % 128 }} ;;
    {{ row(tag ~ '_tail', tail, 'LR13') }}
{% endif %}
{% endmacro %}

    INC LR2 128 ;;
batch:
    SET LR10 CR0 ; SET LR11 LR14 ; SET LR12 LR9 ;;
    {{ normalize('batch', 'LR10', 'LR11') }}
    SET LR3 LR10 ; SET LR4 LR11 ; SET LR7 {{ cr.width }} ;;
{% if out0_d1 // 16 %}
packed_group:
    {{ group('packed', 16 * out0_d2, cr.masks ~ '.L') }}
    DEC LR12 1 ;;
    BNE LR12 CR0 packed_group ;;
{% endif %}
{% if out0_d1 % 16 %}
    {{ group('short', (out0_d1 % 16) * out0_d2, cr.masks ~ '.H') }}
{% set gap = (16 * out0_d2 + 127) // 128 - ((out0_d1 % 16) * out0_d2 + 127) // 128 %}
{% if gap %}
    SET LR13 CR0 ;;
    INC LR13 {{ gap }} ;;
padding:
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 padding ;;
{% endif %}
{% endif %}
    INC LR14 1 ;;
    BLT.S LR14 LR15 batch ;;
    HALT ;;
