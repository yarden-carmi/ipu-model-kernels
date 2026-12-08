{% set pack = [1, 128 // out0_d2] | max %}
{% set full = out0_d3 // pack %}
{% set tail = out0_d3 % pack %}
{% set blocks = (in1_d1 + 127) // 128 %}
{% set stride = in1_d3 * blocks %}
{% macro gather(count, mask, tag, repeat=false) %}
    # The source byte selects the channel; the destination walks packed (x,y).
    SET LR9 LR11 ; LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR7 CR0 ; INC LR4 1 ;;
{% for x in range(count) %}
{% if out0_d2 > 1 %}
{{ tag }}_y{{ x }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD8 7 ; ADD LR9 LR9 LR8 ; INC LR6 {{ stride }} ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR7 {{ cr.y_bound }} {{ tag }}_y{{ x }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD8 7 ; ADD LR9 LR9 LR8 ; SUB LR6 LR6 LR15 ; SET LR7 CR0 ; {% if x + 1 < count %}LD.MULT R0 LR6 {{ cr.in1 }}{% else %}LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if repeat %}; INC LR10 1 ; BLT.S LR10 {{ cr.group_bound }} {{ tag }}{% endif %} ;;
{% endmacro %}

plane:
    ADD LR6 LR1 LR13 ; SET LR10 CR0 ;;
{% if full %}
full_group:
    {{ gather(pack, cr.store_mask, 'full_group', full > 1) }}
{% endif %}
{% if tail %}
    {{ gather(tail, cr.tail_mask, 'tail_group') }}
{% endif %}
{% if out0_d0 > 1 %}
    ADD LR13 LR13 LR5 ; INC LR12 1 ; BLT.S LR12 {{ cr.batch_bound }} plane ;;
{% endif %}
    BGE.S LR14 {{ cr.channel_bound }} done ;;
{% if blocks > 1 %}
    BEQ LR3 {{ cr.last_lane }} next_block ;;
{% endif %}
    ADD LR3 LR3 LR8 ; INC LR14 1 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; BEQ LR0 CR0 plane ;;
{% if blocks > 1 %}
next_block:
    SET LR3 CR0 ; INC LR1 1 ; INC LR14 1 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; BEQ LR0 CR0 plane ;;
{% endif %}
done:
    HALT ;;
