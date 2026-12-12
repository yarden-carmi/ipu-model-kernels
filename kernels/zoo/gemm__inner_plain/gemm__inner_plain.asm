{# Gather input scalars in place, processing a row of output channels. #}
{% macro mac(scalar, first=false, prefetch=true, control='') %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endif %}{{ control }} ;;
{% endmacro %}
{% macro chunk(label, count, limit, next_chunk='') %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% if count > 1 %} ; DEC LR6 1{% endif %} ;;
{% if count > 1 %}
{{ label }}:
    {{ mac('LR6', control=' ; INC LR6 1 ; BLT.S LR6 ' ~ limit ~ ' ' ~ label) }}
{% endif %}
    {# MULT sees the incremented lane index; the branch sees its old value. #}
    {{ mac('LR6', prefetch=false, control=(' ; INC LR6 1' if count > 1 else '') ~ next_chunk) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
row:
    SET LR11 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
block:
    SET LR2 LR8 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
{% if bias %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', first=true, prefetch=false) }}
{% else %}
    {{ mac('CR0', first=true, prefetch=false, control=' ; INC LR4 1') }}
{% endif %}
{% if k >= 128 %}
full_chunk:
    {{ chunk('full_lane', 128, cr.full_lane_limit, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_chunk_limit ~ ' full_chunk') }}
{% endif %}
{% if k % 128 %}
    {{ chunk('tail_lane', k % 128, cr.tail_lane_limit) }}
{% endif %}
    INC LR11 1 ; BLT.S LR11 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} row ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B block ;;
