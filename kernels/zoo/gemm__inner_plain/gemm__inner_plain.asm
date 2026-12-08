{% macro mac(first=false) %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}{% endmacro %}
{% macro next_input() %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.channel_step }}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1{% endmacro %}
{% set bs = 2 if 16 < k <= 128 else 1 %}
{% set interleave = false %}
    SET LR0 CR0 ; SET LR1 {{ cr.batches }} ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; DEC LR10 1 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
batch:
    SET LR6 {{ cr.channels }} ; SET LR7 LR5 ;;
channel:
    SET LR11 {{ cr.width }} ; SET LR13 CR0 ; SET LR15 LR7 ;;
{% if bias %}
    LD.MULT.CYCLIC LR15 {{ cr.w }} LR8 ; INC LR15 1 ;;
{% endif %}
spatial:
    SET LR7 LR15 ; ADD LR4 LR2 LR13 ; SET LR12 {{ cr.reduction }} ;;
{% if bias %}
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 {% if interleave %}; SET LR9 LR4{% endif %} ;;
{% else %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 {% if interleave %}; SET LR9 LR4{% endif %} ;;
{% endif %}
{% macro block(count, first=false, final=false, repeat=false, peel=false) %}
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR3 LR5 {% if interleave %}; SET LR4 LR9{% endif %} ;;
{% for j in range(count) %}
{% if k <= 16 %}
    {{ mac(first and loop.first) }} ; INC LR3 1 ;;
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    {{ mac() }} {% if loop.last and interleave and not final %}; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.width }}{% elif not final or not loop.last %}; {{ next_input() }}{% endif %} {% if loop.last and (repeat or peel) %}; DEC LR12 1 {% if repeat %}; BNE LR12 CR1 block{% endif %}{% endif %} ;;
{% else %}
    {{ mac(first and loop.first) }} ; INC LR3 1 {% if not final or not loop.last %}; {{ next_input() }}{% endif %} {% if loop.last and (repeat or peel) %}; DEC LR12 1 {% if repeat %}; BNE LR12 CR1 block{% endif %}{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% if not bias and k > bs %}
    {{ block(bs, first=true, peel=true) }}
{% endif %}
{% if k > bs * (1 if bias else 2) %}
block:
    {{ block(bs, repeat=true) }}
{% endif %}
    {{ block((k-1)%bs+1, first=not bias and k <= bs, final=true) }}
{% if not bias %}
    INC LR7 1 ;;
{% endif %}
    {{ store(cr.tail) }} ; DEC LR11 1 ; BNE LR11 CR1 spatial ;;
channel_done:
    DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR1 batch ;;
    HALT ;;
