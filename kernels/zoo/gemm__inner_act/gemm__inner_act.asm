{# Gather input scalars in place, processing a row of output channels. #}
{% macro mac(prefetch, control='', first=false) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endif %}{{ control }} ;;
{% endmacro %}
{% macro chunk(label, count, limit, control='', first=false) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR6 CR0 ;;
{% if first %}
    {{ mac(true, first=true) }}
    {{ mac(count > 1, ' ; INC LR6 1' if count > 1 else control) }}
{% endif %}
{% if count > (2 if first else 1) %}
{{ label }}:
    {{ mac(true) }}
    {{ mac(true, ' ; INC LR6 1 ; BLT.S LR6 ' ~ limit ~ ' ' ~ label) }}
{% endif %}
{% if not first or count > 1 %}
    {{ mac(true) }}
    {{ mac(false, control) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
row:
    SET LR11 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
block:
    SET LR2 LR8 ; SET LR3 CR0 ;;
    DEC LR2 1{% if not bias %} ; INC LR4 2{% endif %} ;;
{% if bias %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
{% macro load_coeff() %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
{% endmacro %}
    {{ load_coeff() }}
{% if k > 128 %}
    {{ chunk('first_lane', 128, cr.full_limit, '', not bias) }}
{% if k > 256 %}
full_chunk:
    {{ load_coeff() }}
    {{ chunk('full_lane', 128, cr.full_limit, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.last_chunk ~ ' full_chunk') }}
{% endif %}
    {{ load_coeff() }}
{% endif %}
    {{ chunk('tail_lane', (k - 1) % 128 + 1, cr.tail_limit, '', not bias and k <= 128) }}
    INC LR11 1 ; BLT.S LR11 {{ cr.blocks }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    ADD LR8 LR8 {{ cr.chunks }} ; INC LR9 1 ; BLT.S LR9 {{ cr.rows }} row ;;
    HALT ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B block ;;
