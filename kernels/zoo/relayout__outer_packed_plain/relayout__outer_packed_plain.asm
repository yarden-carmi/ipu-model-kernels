{# Stream identical packed layouts, clearing padding in each group. #}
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
{% set padding = ((4 * in0_d2 + 127) // 128) - ((valid + 127) // 128) %}
{% if padding > 32 %}
    SET LR3 CR0 ;;
{{ tag }}_padding:
    {{ copy(cr.zero_mask, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.packed_padding_limit ~ ' ' ~ tag ~ '_padding') }}
{% else %}
{% for i in range(padding) %}
    {{ copy(cr.zero_mask) }}
{% endfor %}
{% endif %}
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
plane:
{% if (in0_d3 + 3) // 4 > 1 %}
{% if (in0_d3 + 3) // 4 - 1 <= 32 and ((in0_d3 + 3) // 4 - 1) * ((4 * in0_d2 + 127) // 128) <= 64 %}
{% for i in range((in0_d3 + 3) // 4 - 1) %}
    {{ group(4 * in0_d2, cr.packed_regular_mask, cr.packed_full_limit, 'regular') }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
groups:
    {{ group(4 * in0_d2, cr.packed_regular_mask, cr.packed_full_limit, 'regular') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.packed_groups_limit }} groups ;;
{% endif %}
{% endif %}
    {{ group(((in0_d3 - 1) % 4 + 1) * in0_d2, cr.packed_final_mask, cr.packed_final_limit, 'final') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.packed_planes_limit }} plane ;;
    HALT ;;
