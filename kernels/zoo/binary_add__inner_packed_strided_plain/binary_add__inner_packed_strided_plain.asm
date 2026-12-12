{# Gather the strided operand into the accumulator, then use the seed's
   vector add and fused store for the identically packed whole operand. #}
{% set aligned = in0_d1 * in0_d2 % 128 == 0 %}
{% set stride = in0_d0 * in0_d1 %}
{% set tail = out0_d1 % 256 * out0_d2 %}
{% set full = out0_d1 // 256 * 2 * out0_d2 + tail // 128 %}
{% set padding = (out0_d1 + 255) // 256 * 2 * out0_d2 - full - (1 if tail % 128 else 0) %}
{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for i in range(27)|reverse %}
{% if n // (2 ** i) % 2 or n >= 2 ** (i+1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if n // (2 ** i) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
{% macro row(id, mask, repeat) %}
{{ id }}_row:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{{ id }}_element:
{% if aligned %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full_one }}.H ; INC LR2 1 ; INC LR7 1 ;;
{% else %}
    SET LR13 LR3 ; SET LR14 CR0 ;;
{{ id }}_plane:
    BLT.S LR13 {{ cr.plane }} {{ id }}_source_row ;;
    SUB LR13 LR13 {{ cr.plane }} ; ADD LR14 LR14 {{ cr.plane_rows }} ; B {{ id }}_plane ;;
{{ id }}_source_row:
    BLT.S LR13 LR10 {{ id }}_load ;;
    DEC LR13 128 ; INC LR14 1 ; B {{ id }}_source_row ;;
{{ id }}_load:
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full_one }}.H ; INC LR2 1 ; INC LR7 1 ;;
{% endif %}
    BLT.S LR7 {{ cr.out0_d2 }} {{ id }}_column ;;
    SET LR7 CR0 ;;
{% if aligned %}
    INC LR6 {{ in0_d0 % 128 }} ; INC LR5 {{ in0_d0 // 128 }} ;;
    BLT.S LR6 LR10 {{ id }}_base_ready ;;
    DEC LR6 128 ; INC LR5 1 ;;
{{ id }}_base_ready:
    SET LR4 LR6 ;;
{% else %}
    ADD LR5 LR5 {{ cr.out0_d0 }} ;;
{% endif %}
    SET LR3 LR5 ; B {{ id }}_next ;;
{{ id }}_column:
{% if aligned and stride % 128 %}
    ADD LR3 LR3 {{ cr.source_step }} ; INC LR4 {{ stride % 128 }} ;;
    BLT.S LR4 LR10 {{ id }}_next ;;
    DEC LR4 128 ; INC LR3 1 ;;
{% else %}
    ADD LR3 LR3 {{ cr.source_step }} ; BLT.S LR2 LR15 {{ id }}_element ;;
    B {{ id }}_store ;;
{% endif %}
{{ id }}_next:
    BLT.S LR2 LR15 {{ id }}_element ;;
{{ id }}_store:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 {% if repeat %}; DEC LR9 1{% endif %} ;;
{% if repeat %}
    BLT.S CR0 LR9 {{ id }}_row ;;
{% endif %}
{% endmacro %}

    INC LR10 128 ;;
batch:
{% if aligned %}
    SET LR5 LR11 ; SET LR6 LR12 ;;
    SET LR3 LR11 ; SET LR4 LR12 ;;
{% else %}
    SET LR5 LR8 ; SET LR3 LR8 ;;
{% endif %}
    SET LR7 CR0 ;;
{% if full %}
    {{ literal('LR9', full) }}
    SET LR15 CR0 ;;
    INC LR15 127 ;;
    {{ row('full', cr.full_one ~ '.L', true) }}
{% endif %}
{% if tail % 128 %}
    SET LR15 CR0 ;;
    INC LR15 {{ tail % 128 - 1 }} ;;
    {{ row('tail', cr.tail_zero ~ '.L', false) }}
{% endif %}
{% if padding %}
    {{ literal('LR9', padding) }}
zero_row:
    ACTIVATE.QUANTIZE identity {{ cr.tail_zero }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR9 1 ;;
    BLT.S CR0 LR9 zero_row ;;
{% endif %}
    INC LR8 1 {% if aligned %}; INC LR12 1{% endif %} ;;
    BGE.S LR8 {{ cr.out0_d0 }} finish ;;
{% if aligned %}
    BLT.S LR12 LR10 batch ;;
    SET LR12 CR0 ; INC LR11 1 ;;
{% endif %}
    B batch ;;
finish:
    HALT ;;
