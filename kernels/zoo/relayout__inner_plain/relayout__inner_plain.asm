{# Gather the four consecutive width rows into each packed group. #}
{% macro group(tag, count) %}
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for slot in range(count) %}
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{{ tag }}_slot{{ slot }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; BLT.S LR2 {{ cr.store_limit }} {{ tag }}_nostore{{ slot }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{{ tag }}_nostore{{ slot }}:
    BLT.S LR6 {{ cr.width }} {{ tag }}_more{{ slot }} ;;
    INC LR1 1 ; B {{ tag }}_end{{ slot }} ;;
{{ tag }}_more{{ slot }}:
    BLT.S LR5 LR7 {{ tag }}_next{{ slot }} ;;
    SET LR5 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR6 1 ; B {{ tag }}_slot{{ slot }} ;;
{{ tag }}_next{{ slot }}:
    INC LR5 1 ; INC LR6 1 ; B {{ tag }}_slot{{ slot }} ;;
{{ tag }}_end{{ slot }}:
{% endfor %}
{% set valid = count * in0_d3 %}
{% if valid % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.group_tail if count == 4 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
{% set padding = ((4 * in0_d3 + 127) // 128) - ((valid + 127) // 128) %}
{% if padding > 32 %}
    SET LR11 CR0 ;;
{{ tag }}_padding:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.pad_limit }} {{ tag }}_padding ;;
{% else %}
{% for i in range(padding) %}
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; DEC LR4 1 ;;
plane:
{% if in0_d2 // 4 %}
    SET LR10 CR0 ;;
group_loop:
    {{ group('full', 4) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.groups }} group_loop ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{ group('partial', in0_d2 % 4) }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.planes }} plane ;;
    HALT ;;
