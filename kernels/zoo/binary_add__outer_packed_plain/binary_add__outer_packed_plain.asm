{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
{% macro segment(valid, total, tag, tail) %}
{% set full = valid // 128 %}
{% set rem = valid % 128 %}
{% set zeros = total - full - (1 if rem else 0) %}
{% if full > 1 %}
    SET LR10 CR0 ;;
full_{{ tag }}:
{% endif %}
{% if full %}
    {{ add_row('CR15') }}
{% if full > 1 %}
    INC LR10 1 ; BLT.S LR10 {{ cr.full_count if tag == 'pair' else cr.odd_count }} full_{{ tag }} ;;
{% endif %}
{% endif %}
{% if rem %}
    {{ add_row(tail) }}
{% endif %}
{% if zeros > 1 %}
    SET LR10 CR0 ; SET LR11 {{ cr.odd_count }} {% if zeros > out0_d1 // 128 %}; INC LR11 {{ zeros - out0_d1 // 128 }}{% endif %} ;;
zero_{{ tag }}:
{% endif %}
{% if zeros %}
    {{ add_row(cr.zero) }}
{% if zeros > 1 %}
    INC LR10 1 ; BLT.S LR10 LR11 zero_{{ tag }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% set blocks = (2 * out0_d1 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
outer:
{% if out0_d3 // 2 %}
{% if out0_d3 // 2 <= 32 and blocks == 1 %}
{% for i in range(out0_d3 // 2) %}
    {{ segment(2 * out0_d1, blocks, 'pair' ~ i, cr.tail) }}
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
pairs:
    {{ segment(2 * out0_d1, blocks, 'pair', cr.tail) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.pairs }} pairs ;;
{% endif %}
{% endif %}
{% if out0_d3 % 2 %}
    {{ segment(out0_d1, blocks, 'odd', cr.last_mask) }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.outer }} outer ;;
    HALT ;;
