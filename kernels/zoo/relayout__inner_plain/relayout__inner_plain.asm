{# Gather one column into each output row, retaining the input row stride. #}
{% macro gather(tag, size, span, mask, end) %}
    ADD LR3 LR3 {{ cr.step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR7 {{ cr.before }} ; ADD LR8 LR3 {{ span }} ;;
{% if size > 1 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 {{ cr.before }} ; ADD LR3 LR3 {{ cr.step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BNE LR3 LR8 {{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 {{ cr.before }} ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; {{ end }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 LR1 ; SET LR10 {{ cr.columns }} ; SET LR13 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if in0_d2 > 128 %}SET LR14 CR0 ;; INC LR14 128 ;;{% endif %}
column:
    SUB LR3 LR12 {{ cr.step }} ; SET LR9 {{ cr.blocks }} ;;
{% if in0_d1 > 128 %}
block:
    {{ gather('full_gather', 128, cr.span, cr.active, 'DEC LR9 1 ; BNE LR9 CR1 block') }}
{% endif %}
    {{ gather('tail_gather', (in0_d1 - 1) % 128 + 1, cr.tail_span, cr.tail, 'DEC LR10 1 ; BEQ LR10 CR1 next_batch') }}
    ADDBI LRD4 1 ; INC LR13 1 ;;
    {% if in0_d2 > 128 %}
    BLT.S LR13 LR14 column ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    INC LR12 1 ;;
    {% endif %}
    B column ;;
next_batch:
    ADD LR1 LR1 {{ cr.batch_rows }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
