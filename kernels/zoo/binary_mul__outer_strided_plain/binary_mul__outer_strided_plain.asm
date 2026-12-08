{% macro gather() -%}
    MULT.EE LR3 {{ cr.coefficient }} 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;
{%- endmacro %}
{% macro row(label, count, bound, ds) %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if count > 1 %}
    # Multiply sees the old R0; the load uses the incremented pointer.
    {{ gather() }} ADD LR5 LR5 {{ cr.blocks }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if count > 2 %}
{{ label }}:
    # LRD10 contains packed bytes, so branch on a separate scalar counter.
    {{ gather() }} ADDBI LRD10 1 ; ADD LR5 LR5 {{ cr.blocks }} ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR6 {{ bound }} {{ label }} ;;
{% endif %}
{% endif %}
    # Drain the pipeline without reading past the final feature.
    {{ gather() }} {% if count > 1 %}ADDBI LRD10 1 ;{% endif %} ADD LR5 LR5 {{ cr.blocks }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% set features = out0_d1 * out0_d3 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR4 LR2 ; SET LR14 CR0 ;;
sequence:
    SET LR5 LR4 ;;
{% if features > 128 %}
{{ row('full_features', 128, cr.full_loop_end, cr.active) }}
{% endif %}
{{ row('tail_features', (features - 1) % 128 + 1, cr.tail_loop_end, cr.tail) }}
    INC LR3 1 ; INC LR14 1 ;;
    BGE.S LR14 {{ cr.in0_d1 }} next_batch ;;
    BLT.S LR3 {{ cr.row_width }} sequence ;;
    SET LR3 CR0 ; INC LR4 1 ;;
    BEQ CR0 CR0 sequence ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_stride }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.in0_d0 }} batch ;;
    HALT ;;
