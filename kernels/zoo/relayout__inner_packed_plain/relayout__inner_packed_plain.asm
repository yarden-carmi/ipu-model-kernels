{# Transpose packed spatial rows into channel lanes. #}
{% macro channels(n, suffix, mask) %}
    SET LR3 LR10 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% set count = (in0_d1 % 128) if n == 'tail' else 128 %}
    {% if count * ((in0_d3 * 9 + 127) // 128 + (in0_d3 * ((in0_d2 - 1) % 9 + 1) + 127) // 128) < 350 %}
    {% for block in range((count + 31) // 32) %}
    {% for k in range(32) %}
    {% set i = block * 32 + k %}
    {% if i < count %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if i > 0 %}; ADDBI LRD6 1{% endif %} {% if i + 1 < count %}; ADD LR3 LR3 {{ cr.packed_plane }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% else %}
ch_{{ suffix }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.packed_plane }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_tail_count if n == 'tail' else cr.active ~ '.H' }} ch_{{ suffix }} ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro pixel(suffix) %}
    SET LR10 LR12 ;;
    {% if in0_d1 // 128 %}
    SET LR11 CR0 ;;
blocks_{{ suffix }}:
    {{ channels('full', suffix ~ '_full', cr.active) }}
    ADD LR10 LR10 LR9 ;;
    INC LR11 1 ; BLT.S LR11 {{ cr.channel_full_count }} blocks_{{ suffix }} ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    {{ channels('tail', suffix ~ '_tail', cr.tail_channels) }}
    {% endif %}
{% endmacro %}
{% macro group(valid, suffix) %}
    {% for chunk in range((valid + 127) // 128) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
px_{{ suffix }}_{{ chunk }}:
    {{ pixel(suffix ~ '_' ~ chunk) }}
    ADDBI LRD4 1 ; INC LR13 1 ; BLT.S LR13 {{ ('CR6.H' if (chunk + 1) * 128 <= valid else (cr.regular_pixels if suffix == 'regular' else cr.final_pixels)) }} px_{{ suffix }}_{{ chunk }} ;;
    INC LR12 1 ;;
    {% endfor %}
    {% for chunk in range((valid + 127) // 128, (9 * in0_d3 + 127) // 128) %}INC LR12 1 ;;{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
    SET LR2 CR0 ; SET LR14 CR0 ; SET LR9 {{ cr.packed_plane }} ;;
    {% for i in range(7) %}ADD LR9 LR9 LR9 ;;{% endfor %}
batch:
    SET LR12 LR2 ;;
    {% if in0_d2 > 9 %}
    SET LR15 CR0 ;;
groups:
    {{ group(9 * in0_d3, 'regular') }}
    INC LR15 1 ; BLT.S LR15 {{ cr.group_count_new }} groups ;;
    {% endif %}
    {{ group(((in0_d2 - 1) % 9 + 1) * in0_d3, 'final') }}
    ADD LR2 LR2 {{ cr.packed_batch }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_count_new }} batch ;;
    HALT ;;
