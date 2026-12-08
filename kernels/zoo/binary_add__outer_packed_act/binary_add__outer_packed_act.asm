{% set width = out0_d2 %}
{% set pack = [1, 128 // width] | max %}
{% set full = out0_d3 // pack %}
{% set tail = out0_d3 % pack %}
{# Keep the packed input in one cyclic slot and replace it after its last read. #}
{% macro prefetch() %}
; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
{% endmacro %}
{% macro group(count, branch='', counter=false) %}
{% set ns = namespace(src=0, dst=0) %}
{% for slot in range(count) %}
{% set offset = slot * width %}
{% set last = loop.last %}
{# Legal window starts need no scatter. Other slots move eight lanes per word. #}
{% if offset % 16 <= 3 or offset % 16 >= 13 %}
    MULT.RC.VE {{ 'LR0' if slot == 0 else 'LR3' }} CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if slot == 0 and count > 1 %}; SET LR4 LR8 ; SET LR5 LR9 ; SET LR3 {{ cr.width }}{% endif %} {{ prefetch() if last else '' }} ;;
{% else %}
{% for chunk in range((width + 7) // 8) %}
{% set dst = [chunk * 8, width - 8] | min if width >= 8 else 0 %}
{% set src = offset + dst %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD8 0 ; ADDBI LRD4 {{ src - ns.src }} ; ADDBI LRD8 {{ dst - ns.dst }} {{ prefetch() if last and loop.last else '' }} ;;
{% set ns.src = src %}
{% set ns.dst = dst %}
{% endfor %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR2 1 ; INC LR6 1 ; LD.MULT R0 LR2 {{ cr.in1 }}
    {%- if last %}{% if ns.dst %}; ADDBI LRD8 {{ -ns.dst }}{% endif %} {{ branch }}
    {%- elif slot != 0 %} ; INC LR3 {{ width }}
    {%- elif counter %} ; INC LR7 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
{% if tail %}
plane:
    SET LR7 CR0 ;;
{% endif %}
packed:
{% if not tail %}
    {{ group(pack, '; BLT.S LR1 ' ~ cr.packed_end ~ ' packed') }}
{% else %}
    {% if full %}{{ group(pack, '; BLT.S LR7 ' ~ cr.full_end ~ ' packed', true) }}{% else %}NOP ;;{% endif %}
    {{ group(tail, '; BLT.S LR1 ' ~ cr.packed_end ~ ' plane') }}
{% endif %}
    HALT ;;
