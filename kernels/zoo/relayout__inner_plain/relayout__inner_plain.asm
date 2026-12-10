{# Stream the lane dimension into groups of 256 adjacent input rows. #}
{% macro group(tag, count, padding, partial) %}
    SET LR14 CR0 ; SET LR6 {{ cr.idx_lo if in0_d2 % 8 == 0 else 'CR0' }} ; SET LR7 {{ 'LR8' if in0_d2 % 8 == 0 else 'CR0' }} ;;
    SET LR11 CR0 ;;
row_{{ tag }}:
    SET LR10 CR0 ; SET LR9 CR0 ; SET LR4 {{ cr.idx_lo if in0_d2 % 8 == 0 else 'CR0' }} ;;
    SET LR5 {{ 'LR8' if in0_d2 % 8 == 0 else 'CR0' }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
element_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 0 if in0_d2 % 8 == 0 else 7 }} ; INC LR10 {{ 8 if in0_d2 % 8 == 0 else 1 }} ; INC LR9 {{ 8 if in0_d2 % 8 == 0 else 1 }} ; INC LR11 {{ 8 if in0_d2 % 8 == 0 else 1 }} ;;
    ADDBI LRD4 {{ 8 if in0_d2 % 8 == 0 else 1 }} ; ADDBI LRD6 {{ 8 if in0_d2 % 8 == 0 else 1 }} ; BLT.S LR11 LR15 no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR11 CR0 ; SET LR6 {{ cr.idx_lo if in0_d2 % 8 == 0 else 'CR0' }} ;;
    SET LR7 {{ 'LR8' if in0_d2 % 8 == 0 else 'CR0' }} ;;
no_store_{{ tag }}:
    BGE.S LR10 {{ cr.in0_d2 }} row_end_{{ tag }} ;;
    BLT.S LR9 LR15 element_{{ tag }} ;;
    INC LR3 1 ; SET LR9 CR0 ; SET LR4 {{ cr.idx_lo if in0_d2 % 8 == 0 else 'CR0' }} ;;
    SET LR5 {{ 'LR8' if in0_d2 % 8 == 0 else 'CR0' }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    BEQ CR0 CR0 element_{{ tag }} ;;
row_end_{{ tag }}:
    INC LR3 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ count }} row_{{ tag }} ;;
{% if partial %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
{% if padding %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR14 CR0 ;;
pad_{{ tag }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.pad_rows }} pad_{{ tag }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ;;
    DEC LR1 1 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
{% if in0_d1 // 256 %}
    SET LR13 CR0 ;;
groups:
    {{ group('full', cr.group_rows, false, false) }}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.full_groups }} groups ;;
{% endif %}
{% if in0_d1 % 256 %}
    {{ group('tail', cr.tail_rows, ((256 - (in0_d1 % 256)) * in0_d2 // 128), ((in0_d1 % 256) * in0_d2 % 128)) }}
{% endif %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.in0_d0 }} batch ;;
    HALT ;;
