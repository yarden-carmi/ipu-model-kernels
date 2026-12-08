{% set group_rows = (9 * in0_d3 + 127) // 128 %}
{% set tail_elements = ((in0_d2 - 1) % 9 + 1) * in0_d3 %}
{% set tail_rows = (tail_elements + 127) // 128 %}
{% macro rows(n, ds, tag) %}
{% if n > 0 %}
{% if n > 1 %}
    SET LR4 CR0 ;;
    INC LR4 {{n-1}} ;;
{{tag}}:
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 {% if n > 1 %}; DEC LR4 1 ; BLT.S LR0 LR4 {{tag}}{% endif %} ;;
{% endif %}
{% endmacro %}
{% macro packed_group(valid_rows, last_ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(group_rows) %}
{% set mask = cr.active if i < valid_rows - 1 else last_ds if i == valid_rows - 1 else cr.zero_ds %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 {% if i + 1 < group_rows %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ;;
channel:
{% if in0_d2 > 9 %}
    SET LR7 CR0 ;;
group:
{% if group_rows <= 32 %}
    {{ packed_group(group_rows, cr.group_ds) }}
{% else %}
    {{ rows(group_rows-1, cr.active, 'full_rows') }}
    {{ rows(1, cr.group_ds, 'full_tail') }}
{% endif %}
    INC LR7 1 ; BLT.S LR7 LR8 group ;;
{% endif %}
{% if group_rows <= 32 %}
    {{ packed_group(tail_rows, cr.tail_ds) }}
{% else %}
    {{ rows(tail_rows-1, cr.active, 'tail_rows') }}
    {{ rows(1, cr.tail_ds, 'tail_last') }}
    {{ rows(group_rows-tail_rows, cr.zero_ds, 'zero_rows') }}
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.channels_end }} channel ;;
    HALT ;;
