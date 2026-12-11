{# Gather each input row's selected lane into the output's channel lanes. #}
{% macro gather(n, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
{% if n > 32 %}
    DEC LR1 {{ n - 3 }} ;;
{% endif %}
    SUB LR3 LR14 {{ cr.channel_chunks }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ;;
{% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ;;
{% if n > 2 %}
{% if n <= 32 %}
{% for i in range(n - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ;;
{% endfor %}
{% else %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; INC LR1 1 ; BLT.S LR1 CR0 {{ tag }} ;;
{% endif %}
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if n > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 LR10 ;;
height:
    SET LR14 LR15 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    ADDB LRD4 LR13 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d1 // 128 %}
{% if in0_d1 // 128 <= 32 %}
{% for chunk in range(in0_d1 // 128) %}
    {{ gather(128, cr.active, 'full_gather_' ~ chunk) }}
    ADD LR14 LR14 {{ cr.full_width_count }} ;;
{% endfor %}
{% else %}
    SET LR8 CR0 ;;
channel_chunk:
    {{ gather(128, cr.active, 'full_gather') }}
    ADD LR14 LR14 {{ cr.full_width_count }} ; INC LR8 1 ; BLT.S LR8 {{ cr.gather_limit }} channel_chunk ;;
{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather(in0_d1 % 128, cr.width_tail, 'tail_gather') }}
{% endif %}
    INC LR12 1 ; INC LR13 1 ;;
    SET LR1 CR0 ;;
    INC LR1 127 ;;
    INC LR1 1 ;;
    BLT.S LR13 LR1 height_nowrap ;;
    SET LR13 CR0 ; INC LR15 1 ;;
height_nowrap:
    BLT.S LR12 {{ cr.row_step }} height ;;
    ADD LR10 LR10 {{ cr.batch_rows }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
