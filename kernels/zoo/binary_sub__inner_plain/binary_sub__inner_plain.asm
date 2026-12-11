{# Each output row consumes one input row and one folded constant row.
   Prefetch the next constant while storing the preceding result. #}
{% macro subrow(mask, branch='') %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.constant }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
{% set c = (in0_d2 + 127) // 128 %}
{% set n = numel // in0_d2 * c %}
{% if broadcast == 'scalar' and c <= 32 %}
{% macro scalar_row(mask, prefetch=true, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if prefetch %}; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    INC LR1 128 ; SUB LR2 LR0 CR1 ; LD.MULT R1 LR0 {{ cr.constant }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if numel // in0_d2 > 1 %}
scalar_groups:
{% for i in range(c) %}
    {{ scalar_row(cr.tail ~ ('.L' if i == c - 1 else '.H'), true, 'INC LR3 1 ; BLT.S LR3 ' ~ cr.scalar_group_limit ~ ' scalar_groups' if i == c - 1 else '') }}
{% endfor %}
{% endif %}
{% for i in range(c) %}
    {{ scalar_row(cr.tail ~ ('.L' if i == c - 1 else '.H'), i != c - 1) }}
{% endfor %}
    HALT ;;
{% elif n <= 32 %}
{% macro subfast(mask, prefetch, first=false, last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.constant }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if last %}; HALT{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SUB LR2 LR0 CR1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% for i in range(n) %}
    {{ subfast(cr.tail ~ ('.L' if i % c == c - 1 else '.H'), i != n - 1, i == 0, i == n - 1) }}
{% endfor %}
{% elif c == 1 or in0_d2 % 128 == 0 %}
    SET LR1 CR0 ; SUB LR2 LR0 CR1 ;;
subloop:
    {{ subrow(cr.tail ~ ('.L' if c == 1 else '.H'), 'BLT.S LR1 ' ~ cr.limit ~ ' subloop') }}
    {{ subrow(cr.tail ~ ('.L' if c == 1 else '.H')) }}
{% else %}
    SET LR1 CR0 ; SUB LR2 LR0 CR1 ; SET LR3 CR0 ;;
subgroup:
    SET LR5 CR0 ;;
subchunk:
    {{ subrow(cr.tail ~ '.H') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.fullchunks }} subchunk ;;
    {{ subrow(cr.tail ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_limit }} subgroup ;;
{% endif %}
{% if n > 32 %}
    HALT ;;
{% endif %}
