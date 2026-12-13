{# Each RHS row holds two consecutive reduction rows. #}
{% if n == 64 and k % 128 == 0 and k <= 4096 %}
{# Retain the two RHS half-row windows. Ping-pong the query registers so
   the last even product can prefetch the next chunk without a bubble. #}
{% macro mac(half, first=false) -%}
    MULT.RC.VE {{ half }} LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR5 CR0 ; SET LR10 CR0 ;;
    INC LR10 64 ; DEC LR2 1 ;;
group:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR6 LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
{% for c in range(k // 128) %}
    {{ mac('LR0', c == 0) }} SET LR8 {{ 'CR0' if c % 2 == 0 else cr.stream ~ '.L' }} ; SET LR9 {{ cr.stream }}.H ;;
    {{ mac('LR10') }} INC LR8 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
pairs_{{ c }}:
    {{ mac('LR0') }} INC LR8 1 ;;
    {{ mac('LR10') }} INC LR8 1 ; INC LR6 1 ; DEC LR9 1 ; BNE LR9 CR1 pairs_{{ c }} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
{% if c + 1 < k // 128 %}
    {{ mac('LR0') }} INC LR8 1 ; INC LR1 1 ; LD.MULT {{ 'R1' if c % 2 == 0 else 'R0' }} LR1 {{ cr.in0 }} ;;
    {{ mac('LR10') }} INC LR8 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
{% else %}
    {{ mac('LR0') }} INC LR8 1 ;;
    {{ mac('LR10') }} INC LR8 1 ; INC LR1 1 ; INC LR2 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BNE LR4 CR1 next_row ;;
{% endif %}
{% endfor %}
    ADD LR5 LR5 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
next_row:
    DEC LR4 1 ; B row ;;
{% else %}
{% macro chunk(tag, first, count) %}
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR8 1 ;;
{% if count >= 3 %}
    INC LR9 {{ (count - 1) // 2 }} ;;
{{ tag }}_pairs:
    MULT.RC.VE LR10 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; DEC LR9 1 ; BNE LR9 CR1 {{ tag }}_pairs ;;
{% endif %}
{% if count % 2 == 0 %}
    MULT.RC.VE LR10 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; INC LR12 1 ; INC LR8 1 ;;
{% else %}
    INC LR6 1 ; INC LR12 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR10 {{ cr.n }} ; DEC LR2 1 ;;
group:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR6 LR5 ; SET LR12 LR1 ; SET LR7 {{ cr.kchunks }} ;;
{% if k >= 128 %}
    {{ chunk('first', true, 128) }}
{% if k >= 256 %}
    SET LR7 {{ cr.lanes }} ;;
    DEC LR7 1 ;;
more:
    {{ chunk('next', false, 128) }}
    DEC LR7 1 ; BNE LR7 CR1 more ;;
{% endif %}
{% if k % 128 %}
    {{ chunk('tail', false, k % 128) }}
{% endif %}
{% else %}
    {{ chunk('tail', true, k) }}
{% endif %}
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{ cr.kchunks }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR5 LR5 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
{% endif %}
