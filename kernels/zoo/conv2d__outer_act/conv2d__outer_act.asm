{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set blocks = (out0_d1 + 127) // 128 %}

{# Reuse one input column for the vertical taps, streaming channel weights. #}
{% macro vertical(tag, first, end) %}
    SET LR9 LR7 ; SET LR12 CR0 ; SET LR14 LR2 ;;
    SET LR11 LR5 ; ADD LR5 LR5 {{ cr.skip_x }} ;;
    {% if first %}INC LR14 {{ first }} ; INC LR11 {{ first }} ;;{% endif %}
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
ci_{{ tag }}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR10 LR14 ;;
    {% for ky in range(first, end) %}
    {% for digit in range(2 if ky == 2 else 1) %}
    {% set last = loop.last and ky == end - 1 %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR11 {{ 1 + (4 - end if last and end < 3 else 0) + (first if last else 0) }} ; LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 {% if digit == 0 %}{% if ky == first %}; ADD LR9 LR9 {{ cr.width }}{% else %}; INC LR10 1{% endif %}{% endif %}{% if last %} ; INC LR12 1 ; BLT.S LR12 {{ cr.channels }} ci_{{ tag }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ;;
x_tap_{{ b }}:
    {% if padding %}
    BLT.S LR7 CR0 omit_x_{{ b }} ;;
    BGE.S LR7 {{ cr.width }} omit_x_{{ b }} ;;
    {% if in0_d2 == 1 %}
    {{ vertical(b ~ '_only', 1, 2) }}
    {% else %}
    BLT.S LR2 CR0 top_{{ b }} ;;
    BGE.S LR2 {{ cr.ylast }} bottom_{{ b }} ;;
    {{ vertical(b ~ '_mid', 0, 3) }}
    B next_x_{{ b }} ;;
top_{{ b }}:
    {{ vertical(b ~ '_top', 1, 3) }}
    B next_x_{{ b }} ;;
bottom_{{ b }}:
    {{ vertical(b ~ '_bottom', 0, 2) }}
    {% endif %}
    B next_x_{{ b }} ;;
omit_x_{{ b }}:
    ADD LR5 LR5 {{ cr.skip_x }} ;;
next_x_{{ b }}:
    {% else %}
    {{ vertical(b ~ '_valid', 0, 3) }}
    {% endif %}
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.x_taps }} x_tap_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == blocks - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 {% if padding %}; DEC LR2 {{ padding }}{% endif %} ;;
output_y:
    SET LR3 CR0 ;;
    {% if padding %}DEC LR3 {{ padding }} ;;{% endif %}
output_x:
    SET LR5 CR0 ;;
    {% for b in range(blocks) %}{{ block(b) }}{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.ends }}.H output_x ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.ends }}.L output_y ;;
    HALT ;;
