{# Stream the identical packed layouts, masking the final group of each plane. #}
{% set pack = [2, [1, 128 // in0_d3] | max] | min %}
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
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
plane:
{% if (in0_d2 + pack - 1) // pack > 1 %}
{% if pack * in0_d3 <= 128 %}
    SET LR5 CR0 ;;
groups:
    {{ copy(cr.copy_regular_mask_r4, '; INC LR5 1 ; BLT.S LR5 ' ~ cr.copy_group_limit_r4 ~ ' groups') }}
{% else %}
    SET LR5 CR0 ;;
groups:
    {{ group(pack * in0_d3, cr.copy_regular_mask_r4, cr.copy_full_limit_r4, 'regular') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.copy_group_limit_r4 }} groups ;;
{% endif %}
{% endif %}
    {{ group(((in0_d2 - 1) % pack + 1) * in0_d3, cr.copy_final_mask_r4, cr.copy_final_limit_r4, 'final') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.copy_plane_limit_r4 }} plane ;;
    HALT ;;
