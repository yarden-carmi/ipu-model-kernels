{% set pack = [1, 128 // out0_d2] | max %}
{% set chunks = (pack * out0_d2 + 127) // 128 %}
{% set groups = (out0_d3 + pack - 1) // pack %}
{% set channels = out0_d0 * out0_d1 %}
{% if pack * out0_d2 % 128 == 0 and out0_d3 % pack == 0 and channels * groups * chunks > 1 %}
{% macro fast(last) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 LR13 fast_row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ fast(false) }}
    {{ fast(true) }}
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR4 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR5 1 ;;
{% endmacro %}
{% macro group(mask, label) %}
{% if chunks > 1 %}
    SET LR8 CR0 ;;
{{ label }}:
    {{ row(cr.full ~ '.L') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.chunk_limit }} {{ label }} ;;
{% endif %}
    {{ row(mask) }}
{% endmacro %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
channel:
{% if groups > 1 %}
    SET LR6 CR0 ;;
groups:
    {{ group(cr.tail ~ '.L', 'chunks_regular') }}
    INC LR6 1 ; BLT.S LR6 LR14 groups ;;
{% endif %}
    {{ group(cr.last_mask ~ '.L', 'chunks_last') }}
    INC LR7 1 ; BLT.S LR7 {{ cr.limit }} channel ;;
    HALT ;;
{% endif %}
