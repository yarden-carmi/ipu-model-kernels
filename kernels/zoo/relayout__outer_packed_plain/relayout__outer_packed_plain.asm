{# Stream identical packed groups, clearing the tail and padded rows. #}
{% macro copy(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
{% macro group(valid, mask, limit, tag) %}
{% set full = (valid - 1) // 128 %}
{% if full > 32 %}
    SET LR3 CR0 ;;
{{ tag }}_full:
    {{ copy(cr.active, '; INC LR3 1 ; BLT.S LR3 ' ~ limit ~ ' ' ~ tag ~ '_full') }}
{% else %}
{% for i in range(full) %}
    {{ copy(cr.active) }}
{% endfor %}
{% endif %}
    {{ copy(mask) }}
{% set padding = ((2 * in0_d1 + 127) // 128) - ((valid + 127) // 128) %}
{% if padding > 32 %}
    SET LR3 CR0 ;;
{{ tag }}_padding:
    {{ copy(cr.zero_mask, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.r4_padding ~ ' ' ~ tag ~ '_padding') }}
{% else %}
{% for i in range(padding) %}
    {{ copy(cr.zero_mask) }}
{% endfor %}
{% endif %}
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
plane:
{% if (in0_d3 + 1) // 2 > 1 %}
{% if (in0_d3 + 1) // 2 - 1 <= 32 and ((in0_d3 + 1) // 2 - 1) * ((2 * in0_d1 + 127) // 128) <= 64 %}
{% for i in range((in0_d3 + 1) // 2 - 1) %}
    {{ group(2 * in0_d1, cr.r4_regular, cr.r4_full, 'regular') }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
groups:
    {{ group(2 * in0_d1, cr.r4_regular, cr.r4_full, 'regular') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.r4_groups }} groups ;;
{% endif %}
{% endif %}
    {{ group(((in0_d3 - 1) % 2 + 1) * in0_d1, cr.r4_final, cr.r4_final_full, 'final') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.r4_planes }} plane ;;
    HALT ;;
