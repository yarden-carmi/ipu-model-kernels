{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {% for i in range(0, count - 3, 255) %}INC LR8 {{ [255, count - 3 - i]|min }} ;;{% endfor %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if count > 3 %}; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }}{% endif %} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.channel_chunks }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro group(n, tag) %}
    {% set size = n * in0_d3 %}
    {% if size // 128 %}
    SET LR9 CR0 ;;
    {% for i in range(0, size // 128 - 1, 255) %}INC LR9 {{ [255, size // 128 - 1 - i]|min }} ;;{% endfor %}
{{ tag }}_full:
    {{ chunk(128, cr.active, tag ~ '_pixels') }}
    {% if size // 128 > 1 %}DEC LR9 1 ; BGT.S LR9 CR0 {{ tag }}_full ;;{% endif %}
    {% endif %}
    {% if size % 128 %}
    {{ chunk(size % 128, cr.tail if n == 4 else cr.last_tail, tag ~ '_tail') }}
    {% endif %}
    {% set padding_rows = (4 * in0_d3 + 127) // 128 - (size + 127) // 128 %}
    {% if padding_rows > 0 %}
    SET LR8 CR0 ;;
    {% for i in range(0, padding_rows - 1, 255) %}INC LR8 {{ [255, padding_rows - 1 - i]|min }} ;;{% endfor %}
{{ tag }}_padding:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if padding_rows > 1 %}; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }}_padding{% endif %} ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; DEC LR1 1 ;;
batch:
    SET LR13 CR0 ; SET LR14 LR12 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
channel:
    SET LR2 LR14 ; SET LR15 CR0 ;;
    {% if in0_d2 // 4 %}
groups:
    {{ group(4, 'regular') }}
    INC LR15 1 {% if in0_d2 // 4 > 1 %}; BLT.S LR15 {{ cr.groups_limit }} groups{% endif %} ;;
    {% endif %}
    {% if in0_d2 % 4 %}{{ group(in0_d2 % 4, 'final') }}{% endif %}
    ADDBI LRD4 1 ; INC LR13 1 ; INC LR10 1 ;;
    {% if in0_d1 > 128 %}
    BNE LR10 {{ cr.lanes }} no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR14 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR13 {{ cr.channels_limit }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches_limit }} batch ;;
    HALT ;;
