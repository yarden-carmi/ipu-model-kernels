{# Gather a contiguous group of spatial positions for one channel. #}
{% macro group(tag, count) %}
{% set full = count // 128 %}
{% set tail = count % 128 %}
{% if full %}
    SET LR6 CR0 ;;
{{ tag }}_chunk:
    SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
{{ tag }}_element:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR7 {{ tag }}_element ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR6 1 ; BLT.S LR6 {% if tag == 'full' %}{{ cr.chunk_limit }}{% else %}LR9{% endif %} {{ tag }}_chunk ;;
{% endif %}
{% if tail %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
{{ tag }}_tail:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 {% if tag == 'full' %}LR14{% else %}LR15{% endif %} {{ tag }}_tail ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.{{ 'L' if tag == 'full' else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
{% for x in range(((4 * in0_d3 + 127) // 128) - ((count + 127) // 128)) %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; DEC LR4 1 ;;
n_loop:
    SET LR10 CR0 ; SET LR11 LR8 ; SET LR5 CR0 ;;
channel:
    SET LR1 LR11 ; SET LR12 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d2 // 4 %}
group_loop:
    {{ group('full', 4 * in0_d3) }}
    INC LR12 1 ; BLT.S LR12 {{ cr.group_limit }} group_loop ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{ group('last', (in0_d2 % 4) * in0_d3) }}
{% endif %}
    INC LR5 1 ; INC LR10 1 ; BLT.S LR5 {{ cr.lanes }} no_carry ;;
    SET LR5 CR0 ; ADD LR11 LR11 {{ cr.plane }} ;;
no_carry:
    BLT.S LR10 {{ cr.channels }} channel ;;
    ADD LR8 LR8 {{ cr.batch }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches }} n_loop ;;
    HALT ;;
