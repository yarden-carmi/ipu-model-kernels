{# The profiler's two reads per row are compulsory: the input and the
   independently varying folded constant are each consumed exactly once. #}
{% if broadcast == 'none' %}
{# Each output row needs its own input and constant row; neither can be reused
   across rows in the non-broadcast case. Prefetch the next constant below. #}
{% macro subrow(mask, branch='') %}
    LD.MULT R0 LR1 {{ cr.constant }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SUB LR2 LR1 CR1 ;;
{% set c = (in0_d1 + 127) // 128 %}
{% set n = numel // in0_d1 * c %}
{% if n <= 32 %}
{% macro subfast(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_constant }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.constant }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.constant }} ;;
{% for i in range(n) %}
    {{ subfast(cr.tail ~ ('.L' if i % c == c - 1 else '.H'), i != n - 1) }}
{% endfor %}
{% elif c == 1 or in0_d1 % 128 == 0 %}
subloop:
    {{ subrow(cr.tail ~ ('.L' if c == 1 else '.H'), 'BLT.S LR1 ' ~ cr.limit ~ ' subloop') }}
    {{ subrow(cr.tail ~ ('.L' if c == 1 else '.H')) }}
{% else %}
    SET LR3 CR0 ;;
subgroup:
    SET LR5 CR0 ;;
subchunk:
    {{ subrow(cr.tail ~ '.H') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.fullchunks }} subchunk ;;
    {{ subrow(cr.tail ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_limit }} subgroup ;;
{% endif %}
    HALT ;;
{% else %}
{% macro row(mask, prefetch=true, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_one }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.H {{ cr.qf_one }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; SUB LR2 LR0 CR1 ; SET LR3 CR0 ;;
    SET LR4 CR1 ;;
    INC LR4 127 ;;
{% set n = numel // in0_d1 * ((in0_d1 + 127) // 128) %}
{% set c = (in0_d1 + 127) // 128 %}
{% if n <= 32 %}
{% for i in range(n) %}
    {{ row(cr.tail ~ '.L' if i % c == c - 1 else cr.tail ~ '.H', i != n - 1) }}
{% endfor %}
{% elif in0_d1 % 128 == 0 or c == 1 %}
row_loop:
    {{ row(cr.tail ~ ('.L' if c == 1 else '.H'), true, 'BLT.S LR1 ' ~ cr.limit ~ ' row_loop') }}
    {{ row(cr.tail ~ ('.L' if c == 1 else '.H'), false) }}
{% else %}
group:
    SET LR5 CR0 ;;
{% if c > 1 %}
chunk:
    {{ row(cr.tail ~ '.H') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.fullchunks }} chunk ;;
{% endif %}
    {{ row(cr.tail ~ '.L', false) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_limit }} next_group ;;
    HALT ;;
next_group:
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 CR0 group ;;
{% endif %}
    HALT ;;
{% endif %}
