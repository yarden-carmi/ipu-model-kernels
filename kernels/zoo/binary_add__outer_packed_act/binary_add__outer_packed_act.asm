{% set pairs = out0_d3 // 2 %}
{% set groups = pairs + out0_d3 % 2 %}
{% set direct = in0_d2 % 16 <= 3 or in0_d2 % 16 >= 13 %}
{% macro first() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 {% if not direct %}; SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }}{% endif %} ;;
{% endmacro %}
{% macro finish(prepare=false, prefetch=false, branch=false, pair_loop=false, halt=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if prepare and not direct %}; SET LR12 {{ cr.lanes_lo }} ; SET LR13 {{ cr.lanes_hi }}{% endif %}{% if prefetch %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %}{% if branch %}; INC LR8 1 ; BLT.S LR8 {{ cr.loop_bound }} channel{% endif %}{% if pair_loop %}; BLT.S LR4 {{ cr.pair_bound }} packed_pair{% endif %}{% if halt %}; HALT{% endif %} ;;
{% endmacro %}
{% macro pair(prefetch=false, pair_loop=false, halt=false) %}
    {{ first() }}
    {{ finish(true) }}
    {{ second() }}
    {{ finish(prefetch=prefetch, pair_loop=pair_loop, halt=halt) }}
{% endmacro %}
{% macro second() %}
{% if direct %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
{% else %}
    # The packed lane offset is not a legal cyclic window. Gather from the aligned window.
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 ; {% if chunk == 0 %}ADDB LRD10 {{ cr.packed_offset }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1{% else %}ADDBI LRD10 8 ; ADDBI LRD12 8{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; SET LR5 {{ cr.store_start }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 {% if direct %}; SET LR1 {{ cr.packed_offset }}{% endif %} ;;
{% if out0_d3 % 2 == 0 %}
    # Stream packed pairs across channel boundaries. Peel the final pair
    # so the last store does not issue an out-of-bounds prefetch.
{% if out0_d0 * out0_d1 * pairs > 1 %}
packed_pair:
    {{ pair(prefetch=true, pair_loop=true) }}
{% endif %}
    {{ pair(halt=true) }}
{% else %}
{% macro odd_channel(last=false) %}
{% for g in range(groups) %}
{% if g < pairs %}
    {{ pair(prefetch=true) }}
{% else %}
    {{ first() }}
    {{ finish(prefetch=not last, branch=not last, halt=last) }}
{% endif %}
{% endfor %}
{% endmacro %}
{% if out0_d0 * out0_d1 > 1 %}
channel:
    {{ odd_channel() }}
{% endif %}
    {{ odd_channel(last=true) }}
{% endif %}
