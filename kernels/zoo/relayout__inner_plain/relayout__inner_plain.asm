{# Byte 7 selects the current column from each plain input row. #}
{% macro move(mask, advance, next) -%}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD6 {{mask}}
    {% if advance %}; ADDBI LRD6 1{% endif %}
    ; INC LR2 1 {% if next %}; LD.MULT R0 LR2 {{cr.in0}}{% endif %}
{%- endmacro %}

{% macro gather(n, ds, tag) %}
    SET LR7 {{cr.dst_pair}} ; SET LR8 LR2 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% if n <= 32 %}
{% for i in range(n) %}
    {{move(7, i > 0, not loop.last)}} ;;
{% endfor %}
{% else %}
    INC LR8 {{n - 2}} ; {{move(7, false, true)}} ;;
pair_{{tag}}:
    {{move(7, true, true)}} ; BLT.S LR2 LR8 pair_{{tag}} ;;
    {{move(7, true, false)}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; DEC LR5 1 ; SET LR14 CR0 ;;
plane:
    SET LR15 {{cr.src_pair}} ; SET LR10 CR0 ;;
column:
    SET LR2 LR1 ; SET LR6 CR0 ; SET LR11 CR0 ;;
{% if in0_d2 // 128 %}
{% if in0_d2 // 128 <= 32 %}
{% for chunk in range(in0_d2 // 128) %}
    {{gather(128, cr.full_ds, 'full_' ~ chunk)}}
{% endfor %}
{% else %}
full_chunk:
    {{gather(128, cr.full_ds, 'full')}}
    INC LR11 1 ;;
    BLT.S LR11 {{cr.chunk_count}} full_chunk ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{gather(in0_d2 % 128, cr.out_tail, 'tail')}}
{% endif %}
    ADDBI LRD14 1 ; INC LR10 1 ; BLT.S LR10 {{cr.width_bound}} column ;;
    ADD LR1 LR1 {{cr.plane_stride}} ; INC LR9 1 ; BLT.S LR9 {{cr.plane_bound}} plane ;;
    HALT ;;
