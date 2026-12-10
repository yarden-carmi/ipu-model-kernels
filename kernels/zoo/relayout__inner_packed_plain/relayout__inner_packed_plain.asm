{# With width 64, each input row contributes two adjacent output lanes. #}
{% macro gather(tag, pairs, limit, mask) %}
    SET LR7 {{ cr.dest_first }} ; SET LR9 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if pairs > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% if pairs > 2 %}
pairs_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 ; ADDBI LRD6 2 ; INC LR3 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR9 {{ limit }} pairs_{{ tag }} ;;
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6{% if pairs > 1 %} ; ADDBI LRD6 2{% endif %} ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ;;
plane:
    SET LR11 CR0 ; SET LR5 {{ cr.source_pair }} ;;
width:
    SET LR3 LR12 ; SET LR10 CR0 ;;
{% if in0_d2 // 128 %}
chunk:
    {{ gather('full', 64, cr.full_pairs_before_last, cr.active) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather('tail', (in0_d2 % 128 + 1) // 2, cr.tail_pairs_before_last, cr.tail_mask) }}
{% endif %}
    ADDBI LRD4 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.width_last }} width ;;
    ADD LR12 LR12 {{ cr.input_plane }} ; INC LR13 1 ; BLT.S LR13 {{ cr.planes }} plane ;;
    HALT ;;
