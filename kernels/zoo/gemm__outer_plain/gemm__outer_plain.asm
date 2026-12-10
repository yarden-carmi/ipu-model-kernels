{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro chunk(count, label) %}
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
{% if count == 128 %}
{% for group in range(4) %}{% for i in range(31) %}{{ mac(true) }}{% endfor %}{% if group < 3 %}{{ mac(true) }}{% endif %}{% endfor %}
    {{ mac(false, ' ; DEC LR7 1 ; BNE LR7 CR1 full_chunk') }}
{% elif count > 1 %}
{{ label }}_lane:
    {{ mac(true, ' ; BLT.S LR3 ' ~ cr.last_tail ~ ' ' ~ label ~ '_lane') }}
    {{ mac(false) }}
{% else %}
    {{ mac(false) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR11 CR0 ;;
    SET LR12 LR14 ;;
    LD.MULT R1 LR3 {{ cr.w }} ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
batch:
    SET LR6 {{ cr.minusone }} ; SET LR10 {{ cr.n }} ;;
channel:
    SET LR8 CR0 ; SET LR13 {{ cr.xsize }} ;;
xloop:
    SET LR9 {{ cr.ytiles }} ;;
tile:
    ADD LR2 LR11 LR8 ; SET LR4 LR6 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    SUB LR2 LR2 {{ cr.width }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR1 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR1 1 ;;
plane:
    ADD LR2 LR11 LR8 ; SET LR7 {{ cr.chunks }} ;;
    SUB LR2 LR2 {{ cr.width }} ;;
{% if k >= 128 %}
full_chunk:
    {{ chunk(128, 'full') }}
{% endif %}
{% if k % 128 %}
    {{ chunk(k % 128, 'partial') }}
{% endif %}
    DEC LR1 1 ; BNE LR1 CR1 plane ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; DEC LR13 1 ; BNE LR13 CR1 xloop ;;
    SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR11 LR11 LR15 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
