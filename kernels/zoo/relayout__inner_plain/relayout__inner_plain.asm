{# Gather channels into the required two-pixel packed output row. #}
{% macro pixels(tag, slots) %}
    SET LR1 LR11 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{% for chunk in range((2 * in0_d1 + 127) // 128) %}
{% set start = chunk * 128 %}
{% set end = [start + 128, slots * in0_d1] | min %}
{% if start < end %}
{% for slot in range(slots) %}
{% set a = [start, slot * in0_d1] | max %}
{% set b = [end, (slot + 1) * in0_d1] | min %}
{% if a < b %}
{% if a == in0_d1 %}
    SET LR1 LR11 ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
{% if b - a <= 32 %}
{% for i in range(b - a) %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{ b - a - 1 }} ;;
{{ tag }}_{{ chunk }}_{{ slot }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR1 LR1 {{ cr.stride }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR6 {{ tag }}_{{ chunk }}_{{ slot }} ; INC LR3 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% if start >= end %}
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% elif slots == 1 and start < end and end - start < 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% elif slots == 2 and chunk == (2 * in0_d1 - 1) // 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; DEC LR4 1 ;;
n_loop:
    SET LR10 LR8 ; SET LR14 CR0 ;;
h_loop:
    SET LR11 LR10 ; SET LR15 CR0 ; SET LR5 CR0 ;;
{% if in0_d3 // 2 %}
w_loop:
    {{ pixels('pair', 2) }}
    INC LR5 1 ; BLT.S LR5 LR7 pair_no_carry ;;
    SET LR5 CR0 ; INC LR11 1 ;;
pair_no_carry:
    INC LR15 1 ; BLT.S LR15 {{ cr.wlimit }} w_loop ;;
{% endif %}
{% if in0_d3 % 2 %}
    {{ pixels('last', 1) }}
{% endif %}
    ADD LR10 LR10 {{ cr.wchunks }} ; INC LR14 1 ; BLT.S LR14 {{ cr.climit }} h_loop ;;
    ADD LR8 LR8 {{ cr.nstride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.nlimit }} n_loop ;;
    HALT ;;
