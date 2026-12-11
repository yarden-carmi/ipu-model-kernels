{# The logical transpose preserves row order: each item has its own channel rows. #}
{% macro add_row(mask, prefetch=false, limit=cr.penultimate, label='loop', advance=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ limit }} {{ label }}{% elif advance %}; INC LR1 1 ; BLT.S LR1 {{ limit }} {{ label }}{% endif %} ;;
{% endmacro %}

{% set full = cr.tail ~ '.L' %}
{% if out0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.more }} CR0 last ;;
loop:
    {{ add_row(full, true) }}
last:
    {{ add_row(full) }}
{% else %}
item:
    LD.MULT R0 LR1 {{ cr.in0 }}{% if out0_d2 >= 128 %} ; ADD LR5 LR1 {{ cr.full_rows }}{% endif %} ;;
    {% if out0_d2 >= 128 %}
full_row:
    {{ add_row(full, true, 'LR5', 'full_row') }}
    {% endif %}
    {{ add_row(cr.item_tail ~ '.L', false, cr.end_row, 'item', true) }}
{% endif %}
    HALT ;;
