{# The load feeds the next word; the store consumes this word's product. #}
{% macro row(half, control='', next=true) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
    {% if next %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %}
    {% if control %}; {{ control }}{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ;;
{% if plane % 128 != 0 and chunks > 1 %}
    # The branch sees the old LR2, so compare one row before the tail.
    SET LR4 {{ cr.chunks }} ;;
    DEC LR4 2 ;;
full:
    {{ row('L', 'BLT.S LR2 LR4 full') }}
    BGE.S LR4 {{ cr.penultimate }} last ;;
    {{ row('H', 'ADD LR4 LR4 ' ~ cr.chunks ~ ' ; BEQ CR0 CR0 full') }}
last:
    {{ row('H', 'HALT', false) }}
{% else %}
    BGE.S LR0 {{ cr.last }} last ;;
stream:
    {{ row('H', 'BLT.S LR2 ' ~ cr.penultimate ~ ' stream') }}
last:
    {{ row('H', 'HALT', false) }}
{% endif %}
