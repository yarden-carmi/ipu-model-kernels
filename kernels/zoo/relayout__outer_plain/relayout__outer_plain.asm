{# Transpose channel lanes into width lanes, gathering one pixel per input row. #}
{% macro gather(n, mask, tag, limit) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
{% if in0_d2 * in0_d3 != 1 %}
    SUB LR3 LR3 {{ cr.channel_chunks }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ;;
{% endif %}
{% if n > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ;;
{% if n > 2 %}
{% if n <= 32 %}
{% for i in range(n - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ;;
{% endfor %}
{% else %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; INC LR1 1 ; BLT.S LR1 {{ limit }} {{ tag }} ;;
{% endif %}
{% endif %}
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if n > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; DEC LR2 1 ;;
batch:
    SET LR15 CR0 ; SET LR13 CR0 ; SET LR14 LR10 ;;
{% if in0_d2 * in0_d3 == 1 %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
{% endif %}
channel:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR13 ;;
    SET LR3 LR14 ;;
{% if (in0_d2 * in0_d3) // 128 %}
    SET LR12 CR0 ;;
full_chunk:
    {{ gather(128, cr.active, 'full_gather', cr.gather_limit ~ '.L') }}
    ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR12 1 ; BLT.S LR12 {{ cr.full_width_count }} full_chunk ;;
{% endif %}
{% if (in0_d2 * in0_d3) % 128 %}
    {{ gather((in0_d2 * in0_d3) % 128, cr.width_tail, 'tail', cr.gather_limit ~ '.H') }}
{% endif %}
    SET LR1 CR0 ;;
    INC LR1 127 ;;
    INC LR15 1 ; INC LR13 1 ; BLT.S LR13 LR1 no_wrap ;;
    SET LR13 CR0 ; INC LR14 1 ;;
{% if in0_d2 * in0_d3 == 1 %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ;;
{% endif %}
no_wrap:
    BLT.S LR15 {{ cr.channels }} channel ;;
    ADD LR10 LR10 {{ cr.batch_rows }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
