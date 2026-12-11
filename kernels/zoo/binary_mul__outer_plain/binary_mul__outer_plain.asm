{# Source rows contain channels; each word extracts one product into the
   current channel's packed spatial row, without intermediate quantization. #}
{% macro pixel(first, last, final, ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ;
    {% if first %} SET LR9 CR0 {% else %} ADDBI LRD8 1 {% endif %}
    {% if last %} ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% endif %}
    {% if not final %} ; ADD LR4 LR4 {{ cr.step }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 {% endif %} ;;
{% endmacro %}
{% macro chunk(label, last_channel) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR7 CR0 ; SET LR3 CR0 ; SET LR4 LR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{{ label }}:
    {% for h in range(in0_d2) %}
        {% for w in range(in0_d3) %}
            {% set final = h == in0_d2 - 1 and loop.last %}
            {% set last = (h % 9 == 8 and loop.last) or final %}
            {{ pixel(h % 9 == 0 and loop.first, last, final, cr.tail_ds if final else cr.packed_ds) }}
        {% endfor %}
    {% endfor %}
    SET LR4 LR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADDBI LRD6 1 ; INC LR3 1 ; BLT.S LR3 {{ last_channel }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ; DEC LR2 1 ;;
{% if in0_d1 > 128 %}
full_chunk:
    {{ chunk('full_channel', cr.full_last) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_full_chunk }} full_chunk ;;
{% endif %}
    {{ chunk('tail_channel', cr.tail_last) }}
    HALT ;;
