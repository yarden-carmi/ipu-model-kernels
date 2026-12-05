{# Each MAC broadcasts one K element over 128 output channels. #}
{% macro mac(src, first=false) %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro next_weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro chunk(tag, count, more, repair=false, mixed=false) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR15 ;;
    {{ next_weight() }} ; INC LR2 1 ;;
{% if mixed %}
mixed_repair:
    {{ mac('LR3') }} ; {{ next_weight() }} ; INC LR3 1 ;;
    {{ mac('LR3') }} ; {{ next_weight() }} ; BLT.S LR3 LR1 mixed_repair ;;
{% endif %}
{% if count > 1 %}
{{ tag }}:
{% if repair %}
    {{ mac('LR3') }} ; {{ next_weight() }} ; INC LR3 1 ;;
    {{ mac('LR3') }} ; {{ next_weight() }} ; BLT.S LR3 {{ 'LR12' if count == 128 else 'LR14' }} {{ tag }} ;;
{% else %}
    {{ mac('LR3') }} ; {{ next_weight() }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR13' if count == 128 else 'LR14' }} {{ tag }} ;;
{% endif %}
{% endif %}
    {{ mac('LR3') }} ; INC LR3 1{% if repair %} ; {{ next_weight() }} ;;
    {{ mac('LR3') }}{% endif %}{% if more %} ; DEC LR9 1 ; BNE LR9 CR1 {{ more }}{% endif %} ;;
{% endmacro %}
{% set tail = k % 128 %}
{% set rem = (k % 512) // 128 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR13 125 ; INC LR14 {{ [0, tail - 3] | max }} ; DEC LR15 1 ;;
{% if tail == 2 %}
    DEC LR14 1 ;;
{% endif %}
    SET LR10 {{ cr.rows }} ;;
    SET LR12 LR13 ;;
    INC LR12 1 ;;
{% if k >= 512 %}
    SET LR1 CR0 ;;
    INC LR1 63 ;;
{% endif %}
{% if in0_d0 > 1 %}
    SET LR11 CR0 ;;
batch:
    SET LR5 LR11 ; SET LR10 {{ cr.height }} ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR7 LR5 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR2 LR8 ; SET LR9 {{ cr.groups }} ;;
    {{ mac('CR1', true) }} ;;
{% if k >= 512 %}
group:
    {{ chunk('group_first', 128, none) }}
    {{ chunk('mixed_lane', 128, none, mixed=true) }}
    {{ chunk('group_third', 128, none) }}
    {{ chunk('group_last', 128, 'group', true) }}
{% endif %}
{% for j in range(rem) %}
    {{ chunk('remainder_' ~ j, 128, none) }}
{% endfor %}
{% if tail %}
    {{ chunk('tail_lane', tail, none) }}
{% endif %}
    DEC LR6 1 ; INC LR4 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR5 LR5 {{ cr.stride }} ; SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
{% if in0_d0 > 1 %}
    ADD LR11 LR11 {{ cr.tiles }} ;;
    BLT.S LR11 {{ cr.stride }} batch ;;
{% endif %}
    HALT ;;
