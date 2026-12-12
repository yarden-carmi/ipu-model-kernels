{% macro copy_row(mask, next_row=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if next_row %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; BLT.S LR1 {{ cr.pipeline_limit }} copy_rows{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
    {# All physical rows use the same mask. Peel the last store to avoid an out-of-range prefetch. #}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ;;
{% if in0_d0 * in0_d1 * in0_d2 * ((in0_d3 + 127) // 128) > 1 %}
copy_rows:
    {{ copy_row(cr.tail_ds, true) }}
{% endif %}
    {{ copy_row(cr.tail_ds) }}
{% else %}
    {# Wide rows with a partial final chunk need two distinct store masks. #}
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
outer:
    SET LR4 CR0 ;;
full_chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ copy_row(cr.full_ds) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_chunks }} full_chunk ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    {{ copy_row(cr.tail_ds) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.outer_limit }} outer ;;
{% endif %}
    HALT ;;
