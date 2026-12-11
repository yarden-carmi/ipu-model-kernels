{# Gather the packed output's consecutive spatial elements from channel lanes. #}
{% macro group(n, label, mask) %}
    {% set elements = n * in0_d3 %}
    {% set rows = (elements + 127) // 128 %}
    {% set padded = ((9 * in0_d3 + 511) // 512) * 4 %}
    {% if elements // 128 %}
    SET LR8 CR0 ;;
    {% if elements // 128 > 1 %} SET LR10 CR0 ;; INC LR10 {{ elements // 128 }} ;; {% endif %}
{{ label }}_row:
    SET LR6 CR0 ; SET LR7 CR0 ;;
{{ label }}_pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 LR11 ; ADD LR3 LR3 {{ cr.channel_chunks }} ;;
    ADDBI LRD6 1 ;;
    BNE LR6 {{ cr.replicated128 }} {{ label }}_pixel ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR8 1 ;;
    {% if elements // 128 > 1 %} BLT.S LR8 LR10 {{ label }}_row ;; {% endif %}
    {% endif %}
    {% if elements % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;; INC LR10 {{ elements % 128 }} ;;
{{ label }}_tail:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 LR11 ; ADD LR3 LR3 {{ cr.channel_chunks }} ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BLT.S LR8 LR10 {{ label }}_tail ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% endif %}
    {% for i in range(padded - rows) %}
    INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR14 CR0 ; SET LR11 CR0 ; SET LR12 LR1 ;;
channel:
    SET LR3 LR12 ; SET LR9 CR0 ;;
    {% if in0_d2 // 9 %}
full_group:
    {% if in0_d3 * 9 < 128 %}{% else %}{% endif %}
    {{ group(9, 'full', cr.pixel_tail) }}
    SET LR10 CR0 ;; INC LR10 {{ in0_d2 // 9 }} ;;
    INC LR9 1 ;; BLT.S LR9 LR10 full_group ;;
    {% endif %}
    {% if in0_d2 % 9 %}
    {{ group(in0_d2 % 9, 'last', cr.last_pixel_tail) }}
    {% endif %}
    INC LR14 1 ; INC LR11 1 ;;
    BGE.S LR14 {{ cr.channels_limit }} next_batch ;;
    BLT.S LR11 {{ cr.lanes }} channel ;;
    SET LR11 CR0 ; INC LR12 1 ; B channel ;;
next_batch:
    ADD LR1 LR1 {{ cr.batch_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches_limit }} batch ;;
    HALT ;;
