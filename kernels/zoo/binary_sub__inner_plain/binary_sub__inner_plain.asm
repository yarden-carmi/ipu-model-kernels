{# W5: both reads per row are compulsory: the input and the independently
   varying folded constant are each consumed exactly once. For five output
   rows this requires ten row reads; there is no cross-row reuse. #}
{# Each output row needs its own input and constant row; neither can be reused
   across rows in the non-broadcast case. Prefetch the next constant below. #}
{% macro subrow(mask, branch='') %}
    LD.MULT R0 LR1 {{ cr.constant }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
{% set c = (in0_d1 + 127) // 128 %}
{% set n = numel // in0_d1 * c %}
{% if n <= 32 %}
{% macro subfast(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.constant }}{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SUB LR2 LR0 CR1 ; LD.MULT R0 LR0 {{ cr.constant }} ;;
{% for i in range(n) %}
    {{ subfast(cr.tail ~ ('.L' if i % c == c - 1 else '.H'), i != n - 1) }}
{% endfor %}
{% elif c == 1 or in0_d1 % 128 == 0 %}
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
    HALT ;;
