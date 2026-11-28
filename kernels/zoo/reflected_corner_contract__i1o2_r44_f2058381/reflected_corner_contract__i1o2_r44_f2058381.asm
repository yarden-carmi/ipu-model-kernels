// Each packed input row holds two adjacent pixels, each with C channels.
// Accumulate all four corners before quantizing, directly in channel order.
{% set w9 = cr.f9 if format == 'fp32' else cr.k9 %}
{% set w3 = cr.f3 if format == 'fp32' else cr.k3 %}
{% set w1 = cr.f1 if format == 'fp32' else cr.k1 %}
{% macro tap(row, lane, weight, acc, store=false) %}
    LD.MULT R0 {{ row }} {{ cr.in0 }} ;;
    MULT.VE {{ lane }} {{ weight }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; {{ acc }}{% if store %} ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7{% endif %} ;;
{% endmacro %}

{% macro pixel(lane, other_lane, other_top, other_bottom) %}
    {{ tap('LR3', lane, w9, 'ACC.ADD.FIRST') }}
    {{ tap(other_top, other_lane, w3, 'ACC.ADD') }}
    {{ tap('LR4', lane, w3, 'ACC.ADD') }}
    {{ tap(other_bottom, other_lane, w1, 'ACC.ADD', true) }}
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}

{% macro scan(tag) %}
    SET LR3 LR1 ; SET LR4 LR2 ; SET LR9 {{ cr.pitch }} ;;
{{ tag }}_pair:
    // Left exterior neighbor: clamp to the first pixel at the edge.
    BEQ LR9 {{ cr.pitch }} {{ tag }}_left_edge ;;
    SUB LR5 LR3 CR1 ; SUB LR6 LR4 CR1 ; SET LR11 LR15 ; BNE CR0 CR1 {{ tag }}_left_ready ;;
{{ tag }}_left_edge:
    SET LR5 LR3 ; SET LR6 LR4 ; SET LR11 CR0 ;;
{{ tag }}_left_ready:
    {{ pixel('LR0', 'LR11', 'LR5', 'LR6') }}
    {{ pixel('LR0', 'LR15', 'LR3', 'LR4') }}
    {{ pixel('LR15', 'LR0', 'LR3', 'LR4') }}

    // Right exterior neighbor: clamp to the last pixel at the edge.
    BEQ LR9 CR1 {{ tag }}_right_edge ;;
    ADD LR5 LR3 CR1 ; ADD LR6 LR4 CR1 ; SET LR11 CR0 ; BNE CR0 CR1 {{ tag }}_right_ready ;;
{{ tag }}_right_edge:
    SET LR5 LR3 ; SET LR6 LR4 ; SET LR11 LR15 ;;
{{ tag }}_right_ready:
    {{ pixel('LR15', 'LR11', 'LR5', 'LR6') }}
    INC LR3 1 ; INC LR4 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 {{ tag }}_pair ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR8 {{ cr.in0_d2 }} ;;
source_y:
    SET LR2 LR1 ; BEQ LR8 {{ cr.in0_d2 }} upper_ready ;;
    SUB LR2 LR1 {{ cr.pitch }} ;;
upper_ready:
    {{ scan('upper') }}
    SET LR2 LR1 ; BEQ LR8 CR1 lower_ready ;;
    ADD LR2 LR1 {{ cr.pitch }} ;;
lower_ready:
    {{ scan('lower') }}
    ADD LR1 LR1 {{ cr.pitch }} ; DEC LR8 1 ;;
    BNE LR8 CR0 source_y ;;
    DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    SET LR0 CR0 ; SET LR1 {{ cr.in0_d2 }} ; SET LR7 CR0 ;;
    ADD LR1 LR1 {{ cr.in0_d2 }} ; SET LR14 {{ cr.pitch }} ;;
    ADD LR14 LR14 {{ cr.pitch }} ;;
    ADD LR14 LR14 LR14 ;;
transpose_channel:
    SET LR2 CR0 ;;
transpose_x:
    SET LR5 CR0 ;;
transpose_pass:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
transpose_xlane:
    SET LR6 CR0 ; ADD LR8 LR2 LR4 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR5 ;;
transpose_y:
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR3 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD12 LRD10 7 ;;
    ADDBI LRD10 1 ; ADD LR8 LR8 LR14 ; INC LR6 1 ;;
    ADD LR8 LR8 LR14 ;;
    BLT.S LR6 LR1 transpose_y ;;
    INC LR4 1 ; SET LR9 CR0 ;;
    INC LR9 8 ;;
    BLT.S LR4 LR9 transpose_xlane ;;
    BNE LR5 CR0 transpose_low ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR5 1 ;;
    BEQ CR0 CR0 transpose_pass ;;
transpose_low:
    LD.MULT R0 LR7 {{ cr.out0 }} ;;
    MULT.VE LR3 CR1 0 LR3 {{ cr.active }}.H {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR2 8 ;;
    BLT.S LR2 LR14 transpose_x ;;
    INC LR0 1 ;;
    BLT.S LR0 LR15 transpose_channel ;;
    HALT ;;
