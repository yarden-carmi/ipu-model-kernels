{% macro pixel(w, chunk, count) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    ADDBI LRD2 {{ 4*w }} ; SET LR5 CR0 ;;
    ADDB LRD2 LR9 ;;
    SET LR6 LR8 ; SET LR7 CR0 ;;
    {% if chunk %}{% for i in range(chunk) %}ADD LR6 LR6 {{ cr.channel_block_stride }} ;;{% endfor %}{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% if count > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR6 LR6 {{ cr.height }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% if count > 2 %}
gather_{{w}}_{{chunk}}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR6 LR6 {{ cr.height }} ; ADDBI LRD4 1 ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR7 {{ cr.channels_minus_one if chunk == 0 else cr.channels_tail_minus_one }} gather_{{w}}_{{chunk}} ;;
    {% endif %}
    ADDBI LRD4 1 ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_last if count < 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR8 CR0 ;;
height_loop:
{% for w in range(in0_d3 // 4) %}
{% for chunk in range((in0_d1 + 127) // 128) %}
    {{ pixel(w, chunk, [128, in0_d1 - 128*chunk] | min) }}
{% endfor %}
{% endfor %}
    INC LR8 1 ; BLT.S LR8 {{ cr.height_minus_one }} height_loop ;;
    INC LR9 1 ; BLT.S LR9 {{ cr.batch_minus_one }} batch ;;
    HALT ;;
