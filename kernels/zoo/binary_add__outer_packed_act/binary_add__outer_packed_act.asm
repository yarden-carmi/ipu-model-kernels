{% set width = out0_d2 %}
{% set pack = [1, 128 // width] | max %}
{% set tail = out0_d3 % pack %}
{% macro group(count, mask, target, bound, counter=false) %}
{% if count > 1 %}
    SET LR8 {{ cr.lanes_lo }} ; SET LR9 {{ cr.lanes_hi }} ; SET LR4 {{ cr.lanes_lo }} ;;
    SET LR5 {{ cr.lanes_hi }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if count > 1 %}; ADDBI LRD8 {{ width }} ; LD.MULT R0 LR1 {{ cr.in1 }}{% else %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% set ns = namespace(src=0, dst=width) %}
{% for slot in range(1, count) %}
{% set last_slot = loop.last %}
{% for chunk in range((width + 7) // 8) %}
{% set pos = [chunk * 8, [width - 8, 0] | max] | min %}
{% set dst = slot * width + pos %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD4 LRD8 {{ [0, 8 - width] | max }}
    {%- if pos != ns.src %} ; ADDBI LRD4 {{ pos - ns.src }}{% endif %}
    {%- if dst != ns.dst %} ; ADDBI LRD8 {{ dst - ns.dst }}{% endif %}
    {%- if loop.last and not last_slot %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }}
    {%- elif loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0
    {%- endif %} ;;
{% set ns.src = pos %}
{% set ns.dst = dst %}
{% endfor %}
{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in1 }} {% if counter %}; INC LR7 1{% endif %}; BLT.S {{ 'LR7' if counter else 'LR2' }} {{ bound }} {{ target }} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if tail %}
plane:
    SET LR7 CR0 ;;
{% endif %}
{% if out0_d3 >= pack %}
packed:
    {{ group(pack, cr.store_mask, 'packed', cr.full if tail else cr.loop_bound, tail != 0) }}
{% endif %}
{% if tail %}
    {{ group(tail, cr.mask_last, 'plane', cr.loop_bound) }}
{% endif %}
    HALT ;;
