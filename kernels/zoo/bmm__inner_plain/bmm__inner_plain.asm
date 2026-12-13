{# Each RHS row holds two consecutive reduction rows. #}
{% if k % 128 == 0 %}
{# Two scalar broadcasts per packed row. While consuming the penultimate
   pair, prefetch the final pair in a separate cyclic slot. The final two
   products can then prefetch both operands of the next reduction chunk. #}
{% macro mac(slot, acc='ACC.ADD') -%}
    MULT.RC.VE {{ slot }} LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; {{ acc }}
{%- endmacro %}
{% macro opening(acc) %}
    {{ mac('LR0', acc) }} ; INC.MODP2 LR8 CR1 7 ;;
    {{ mac('LR10') }} ; INC LR8 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR10 {{ cr.n }} ; DEC LR2 1 ; INC LR11 128 ;;
    ADD LR13 LR11 LR10 ; SET LR14 LR11 ;;
    DEC LR14 6 ;;
group:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR6 LR5 ; SET LR12 LR1 ; SET LR7 {{ cr.kchunks }} ;;
    SET LR8 LR11 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    {{ opening('ACC.ADD.FIRST') }} B pairs ;;
next_chunk:
    {{ opening('ACC.ADD') }} ;;
pairs:
    {{ mac('LR0') }} ; INC LR8 1 ;;
    {{ mac('LR10') }} ; INC LR8 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; BLT.S LR8 LR14 pairs ;;
    {{ mac('LR0') }} ; INC LR8 1 ; INC LR6 1 ; INC LR12 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR11 ;;
    {{ mac('LR10') }} ; INC LR8 1 ; BEQ LR7 CR1 last_pair ;;
    {{ mac('LR11') }} ; INC LR8 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    {{ mac('LR13') }} ; INC LR8 1 ; DEC LR7 1 ; LD.MULT R0 LR12 {{ cr.in0 }} ; B next_chunk ;;
last_pair:
    {{ mac('LR11') }} ; INC LR8 1 ;;
    {{ mac('LR13') }} ; INC LR8 1 ; INC LR2 1 ; DEC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    SET LR1 LR12 ; BNE LR4 CR0 row ;;
    ADD LR5 LR5 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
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
