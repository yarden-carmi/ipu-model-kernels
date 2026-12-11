{# Each output row fixes the spatial lane and gathers consecutive channels.
   Channels are consecutive physical rows within each spatial row. #}
{% macro gather(chunk, count, mask) %}
{% if chunk == 0 %}
    SET LR3 {{ cr.minus_one }} ; SET LR2 LR4 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
{% if count > 32 %}
gather_{{ chunk }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.channel_stride }} ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR3 {{ cr.full_limit if chunk == 0 else cr.tail_limit }} gather_{{ chunk }} ;;
{% else %}
{% for c in range(count - 1) %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.channel_stride }} ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endfor %}
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; SET LR11 LR1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR1 1 ; {% if chunk == (in0_d1 - 1) // 128 %}INC LR5 4 ; INC LR10 1 ; BEQ LR10 LR8 next_batch{% else %}INC LR2 1 ; SET LR3 {{ cr.minus_one }} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}

    SET LR7 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR10 CR0 ;;
group:
    SET LR5 LR7 ;;
pixel:
{% for chunk in range((in0_d1 + 127) // 128) %}
{% set count = [128, in0_d1 - 128 * chunk] | min %}
    {{ gather(chunk, count, cr.full if count == 128 else cr.tail) }}
{% endfor %}
    BLT.S LR5 LR6 pixel ;;
    ADD LR4 LR4 LR12 ; BEQ LR0 CR0 group ;;
next_batch:
    INC LR7 1 ; BLT.S LR7 LR9 batch ;;
    HALT ;;
