{% macro row(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {{ branch }} ;;
{% endmacro %}
{% macro repeated(count, mask, name) %}
{% if count > 32 %}
    SET LR5 CR0 ;;
{{ name }}:
    {{ row(mask, ' ; INC LR5 1 ; BLT.S LR5 ' ~ (count - 1) ~ ' ' ~ name) }}
{% else %}
{% for i in range(count) %}{{ row(mask) }}{% endfor %}
{% endif %}
{% endmacro %}
{% set full_blocks = (in0_d0 * 64 - 1) // 128 %}
{% set valid = in0_d0 * ((in0_d3 - 1) % 64 + 1) %}
{% set last_blocks = (valid - 1) // 128 %}
{% set zero_blocks = (in0_d0 * 64 + 127) // 128 - last_blocks - 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
plane:
{% set groups = (in0_d3 - 1) // 64 %}
{% if groups > 32 %}
    SET LR4 CR0 ;;
group:
    {{ repeated(full_blocks, cr.full, 'fullblocks') }}
    {{ row(cr.group_mask, ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.groups_full_last ~ ' group') }}
{% else %}
{% for g in range(groups) %}
    {{ repeated(full_blocks, cr.full, 'fullblocks' ~ g) }}
    {{ row(cr.group_mask) }}
{% endfor %}
{% endif %}
    {{ repeated(last_blocks, cr.full, 'lastblocks') }}
{% if zero_blocks == 0 %}
    {{ row(cr.last_mask, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.planes_last ~ ' plane') }}
{% else %}
    {{ row(cr.last_mask) }}
    {{ repeated(zero_blocks - 1, cr.zero, 'zeroblocks') }}
    {{ row(cr.zero, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.planes_last ~ ' plane') }}
{% endif %}
    HALT ;;
