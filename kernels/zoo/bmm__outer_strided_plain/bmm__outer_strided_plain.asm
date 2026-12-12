{% set q = cr.qf_in0 ~ '.L' %}
{% set root = cr.root ~ '.L' %}
{% set one = cr.root ~ '.H' %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% macro count(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for i in range(n // 128) %}
    INC {{ reg }} 128 ;;
{% endfor %}
{% if n % 128 %}    INC {{ reg }} {{ n % 128 }} ;;{% endif %}
{% endmacro %}

{% macro lut(table) %}
    SUB LR8 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR8 ; INC LR8 1 ;;
{% endfor %}
{% endmacro %}

{# LR7 is the chunk, LR15 the last chunk. Each scan leaves LR7 at LR15. #}
{% macro scan(tag, body) %}
    SET LR7 LR0 ;;
    BEQ LR7 LR15 {{ tag }}_tail ;;
{{ tag }}_full:
    {{ body(full, true) }}
    INC LR7 1 ;;
    BLT.S LR7 LR15 {{ tag }}_full ;;
{{ tag }}_tail:
    {{ body(tail, false) }}
{% endmacro %}

{% macro dot(ds, more) %}
    ADD LR8 LR2 LR6 ; ADD LR9 LR3 LR7 ;;
    {{ count('LR10', s0_k) }}
    LD.MULT R0 LR8 {{ cr.in0 }} ; SUB LR9 LR9 LR12 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
dot_{{ 'full' if more else 'tail' }}:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 LR12 ; DEC LR10 1 ; BEQ LR10 CR1 dot_last_{{ 'full' if more else 'tail' }} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 LR12 ; B dot_{{ 'full' if more else 'tail' }} ;;
dot_last_{{ 'full' if more else 'tail' }}:
    MULT.RC.VE LR0 LR5 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.logits }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.logits }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.bias }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.logits }} LR7 ;;
{% endmacro %}

{% macro reduce(tag, base, fmt, op, finish) %}
    SET LR7 LR0 ; LD.MULT R0 LR7 {{ base }} ;;
    BEQ LR7 LR15 {{ tag }}_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; AGG.{{ op }}.FIRST LR0 {{ full }} ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ base }} ; BEQ LR7 LR15 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; AGG.{{ op }} LR0 {{ full }} ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ base }} ; BLT.S LR7 LR15 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ fmt }} ; AGG.{{ op }} LR0 {{ tail }} ; {{ finish }} ; B {{ tag }}_done ;;
{{ tag }}_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ fmt }} ; AGG.{{ op }}.FIRST LR0 {{ tail }} ; {{ finish }} ;;
{{ tag }}_done:
{% endmacro %}

{% macro exponent(ds, more) %}
    LD.MULT R0 LR7 {{ cr.logits }} ;;
    MULT.EE LR10 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR7 ;;
{% endmacro %}

{% macro normalize(ds, more) %}
    LD.MULT.CYCLIC LR7 {{ cr.roots }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {{ count('LR15', (s0_n - 1) // 128) }}
head:
    SET LR5 LR0 ; SET LR6 LR0 ; SUB LR11 LR0 CR1 ;;
    {{ count('LR14', s0_m) }}
query:
{{ scan('bmm', dot) }}
    ADD LR9 LR15 CR1 ; SET LR10 LR0 ;;
    INC LR10 128 ;;
{{ lut(cr.lut_exp2) }}
{{ reduce('max', cr.logits, q, 'MAX', 'ACTIVATE.QUANTIZE identity ' ~ one ~ ' ' ~ q ~ ' ' ~ cr.logits ~ ' LR9') }}
    LD.MULT R1 LR9 {{ cr.logits }} ;;
{{ scan('exp', exponent) }}
{{ lut(cr.lut_reciprocal) }}
{{ reduce('sum', cr.roots, root, 'SUM', 'ACTIVATE.QUANTIZE reciprocal ' ~ one ~ ' ' ~ root ~ ' ' ~ cr.logits ~ ' LR9') }}
    LD.MULT R1 LR9 {{ cr.logits }} ;;
{{ scan('norm', normalize) }}
    INC.MODP2 LR5 CR1 7 ; DEC LR14 1 ; BEQ LR14 CR1 next_head ;;
    BNE LR5 LR0 query ;;
    INC LR6 1 ; B query ;;
next_head:
    ADD LR2 LR2 LR13 ; ADD LR3 LR3 LR13 ; DEC LR1 1 ; BGT.S LR1 CR1 head ;;
    HALT ;;
