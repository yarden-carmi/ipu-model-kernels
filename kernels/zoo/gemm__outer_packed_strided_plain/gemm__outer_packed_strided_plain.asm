{% macro planes(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
{% macro number(r,n) %}
    SET {{ r }} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
{% if (n // 2**bit) % 2 %}    INC {{ r }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ; SET LR15 {{ cr.rows }} ;;
    SET LR13 CR0 ; DEC LR5 1 ;;
    INC LR13 64 ;;
    {{ number('LR7', m // in0_d2) }}
    {{ number('LR12', m % in0_d2) }}
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR6 LR14 ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ planes('LR3') }}
    ADD LR2 LR2 {{ cr.advance }} ; ADD LR6 LR6 LR12 ; ADD LR3 LR3 LR7 ;;
    BLT.S LR6 {{ cr.extent }} no_carry ;;
    SUB LR6 LR6 {{ cr.extent }} ; INC LR3 1 ; SUB LR2 LR2 {{ cr.span }} ;;
no_carry:
    BLT.S LR3 LR13 no_wrap ;;
    SUB LR3 LR3 LR13 ; INC LR2 1 ;;
{% if m // in0_d2 + 1 > 64 %}
    B no_carry ;;
{% endif %}
no_wrap:
    DEC LR10 1 ; BNE LR10 CR1 dot ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR8 {{ cr.width }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.extent }} next_row ;;
    SET LR14 CR0 ; SUB LR8 LR8 {{ cr.span }} ; INC LR11 1 ;;
    BLT.S LR11 LR13 next_row ;;
    SET LR11 CR0 ; INC LR8 1 ;;
next_row:
    DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    HALT ;;
