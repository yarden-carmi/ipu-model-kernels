{% set chunks = (k + 127) // 128 %}
{% set pitch = 8 * ((9 * out0_d3 + 1023) // 1024) %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro number(r,n) %}
    SET {{ r }} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
{% if (n // 2**bit) % 2 %}    INC {{ r }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro preload() %}
{% if chunks <= 4 %}
    SET LR14 LR4 ;;
    DEC LR14 1 ;;
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR{{ c }} ; INC LR14 1 ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; INC LR6 1
{%- endmacro %}
{% macro group(tag, live, tailds) %}
    {{ number('LR11', (live + 127) // 128) }}
    SET LR10 CR0 ;;
    INC LR10 127 ;;
{{ tag }}_row:
{% if live % 128 %}
    BNE LR11 CR1 {{ tag }}_init ;;
    SET LR10 CR0 ;;
    INC LR10 {{ live % 128 - 1 }} ;;
{{ tag }}_init:
{% endif %}
    SET LR7 {{ cr.n }} ;;
    SUB LR7 LR7 LR8 ;;
    ADD LR7 LR7 LR7 ;;
    LD.MULT R0 LR7 {{ cr.b }} ; SET LR9 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.b }} ; INC LR7 1 ; DEC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.w }} ;;
{{ tag }}_dot:
{% if chunks <= 4 %}
{% for c in range(chunks) %}
    MULT.RC.VV LR{{ c }} R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR9 {{ f }} ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1{% if loop.first %} ; INC LR9 1{% endif %}{% if loop.last %} ; DEC LR8 1 ; BEQ LR8 CR1 {{ tag }}_wrap{% endif %} ;;
{% endfor %}
{% else %}
    SET LR14 LR4 ; SET LR1 {{ cr.chunks }} ; INC LR9 1 ;;
    DEC LR14 1 ;;
{{ tag }}_chunk:
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; INC LR14 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR9 {{ f }} ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ; DEC LR1 1 ; BNE LR1 CR1 {{ tag }}_chunk ;;
    DEC LR8 1 ; BEQ LR8 CR1 {{ tag }}_wrap ;;
{% endif %}
{{ tag }}_check:
    BLT.S LR9 LR10 {{ tag }}_dot ;;
{% if live % 128 %}
    BEQ LR11 CR1 {{ tag }}_tail ;;
{% endif %}
    {{ store(f) }} ; DEC LR11 1 ; BNE LR11 CR1 {{ tag }}_row ;;
{% if live % 128 %}
{{ tag }}_tail:
    {{ store(tailds) }} ;;
{% endif %}
{% set padding = pitch - (live + 127) // 128 %}
{% if padding %}
    {{ number('LR13', padding) }}
{{ tag }}_pad:
    {{ store(cr.full ~ '.H') }} ; DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_pad ;;
{% endif %}
    B {{ tag }}_end ;;
{{ tag }}_wrap:
    ADD LR4 LR4 {{ cr.input_width }} ; SET LR8 {{ cr.n }} ; SET LR5 CR0 ;;
    BLT.S LR4 {{ cr.input_end }} {{ tag }}_reload ;;
    B {{ tag }}_check ;;
{{ tag }}_reload:
    {{ preload() }}
    LD.MULT R0 LR5 {{ cr.w }} ; B {{ tag }}_check ;;
{{ tag }}_end:
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 {{ cr.n }} ;;
    DEC LR6 1 ;;
    SET LR15 {{ cr.planes }} ;;
{% for c in range(1, chunks if chunks <= 4 else 1) %}
    SET LR{{ c }} LR{{ c - 1 }} ;;
    INC LR{{ c }} 128 ;;
{% endfor %}
    {{ preload() }}
plane:
    SET LR12 {{ cr.groups }} ;;
group:
    BEQ LR12 CR1 last ;;
    {{ group('regular', 9 * out0_d3, cr.tails ~ '.L') }}
    DEC LR12 1 ; B group ;;
last:
    {{ group('edge', ((out0_d2 - 1) % 9 + 1) * out0_d3, cr.tails ~ '.H') }}
    DEC LR15 1 ; BNE LR15 CR1 plane ;;
    HALT ;;
