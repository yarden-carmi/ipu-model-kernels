{% macro gather(count, mask, tag, n) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; INC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if n > 1 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ count }} {{ tag }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro group(n, tag) %}
    SET LR2 LR10 ;;
    {% if n // 128 %}
    SET LR15 CR0 ;;
{{ tag }}_full:
    {{ gather(cr.full, cr.active, tag ~ '_gather_full', 128) }}
    INC LR15 1 ;; BLT.S LR15 {{ cr.full_count }} {{ tag }}_full ;;
    {% endif %}
    {% if n % 128 %}
    {{ gather(cr.tail_count, cr.tail_mask, tag ~ '_gather_tail', n % 128) }}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;; SET LR9 CR0 ; DEC LR1 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;; SET LR14 LR11 ;;
channel:
    SET LR10 LR14 ; SET LR13 CR0 ;;
    {% if in0_d2 // 2 %}
groups:
    {{ group(in0_d3 * 2, 'regular') }}
    ADD LR10 LR10 {{ cr.pair_stride }} ; INC LR13 1 ;; BLT.S LR13 {{ cr.pair_limit }} groups ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {{ group(in0_d3, 'final') }}
    {% endif %}
    ADDBI LRD4 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.channels_limit }} channel ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR9 1 ;; BLT.S LR9 {{ cr.batches_limit }} batch ;;
    HALT ;;
