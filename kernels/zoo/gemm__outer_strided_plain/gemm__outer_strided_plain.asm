    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
    INC LR15 128 ; INC LR10 {{ in0_d0 }} ; DEC LR6 1 ;;
batch:
    SET LR9 {{ cr.d1 }} ; SET LR1 LR12 ; SET LR14 LR12 ;;
    SET LR2 CR0 ; SET LR8 CR0 ;;
row:
    SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ (n + 127) // 128 }} ;;
tile:
    LD.MULT R0 LR5 {{ cr.w }} ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 LR1 ; SET LR4 LR2 ; SET LR7 LR8 ;;
{% set step = in0_d1 // k %}
{% if in0_d1 % k == 0 and step > 0 and 128 % step == 0 and 128 // step <= 32 and (k + (128 // step) - 1) // (128 // step) <= 32 %}
{% set period = 128 // step %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% macro product(last) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 {{ step }}{% if not last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0{% endif %} ;;
{% endmacro %}
{% for group in range((k + period - 1) // period) %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR4 LR2 ;;
    INC LR3 1 ; DEC LR4 {{ step }} ;;
{% for j in range([period, k - group * period] | min) %}
    {{ product(loop.last and group == (k + period - 1) // period - 1) }}
{% endfor %}
{% endfor %}
    INC LR5 1 ;;
{% else %}
    SET LR13 {{ cr.k }} ;;
dot:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    INC LR5 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 {{ cr.rem }} ; ADD LR3 LR3 {{ cr.delta }} ;;
    ADD LR4 LR4 {{ cr.quot }} ;;
    BLT.S LR7 {{ cr.k }} no_carry ;;
    SUB LR7 LR7 {{ cr.k }} ; SUB LR3 LR3 {{ cr.kpitch }} ; INC LR4 1 ;;
no_carry:
    BLT.S LR4 LR15 normalized ;;
normalize:
    SUB LR4 LR4 LR15 ; INC LR3 1 ;;
    BGE.S LR4 LR15 normalize ;;
normalized:
    DEC LR13 1 ; BNE LR13 CR1 dot ;;
{% endif %}
    DEC LR11 1 ; BEQ LR11 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
    INC LR8 1 ; ADD LR1 LR1 {{ cr.pitch }} ;;
    BLT.S LR8 {{ cr.k }} next_row ;;
    SET LR8 CR0 ; INC LR2 1 ; SET LR1 LR14 ;;
    BLT.S LR2 LR15 next_row ;;
    SET LR2 CR0 ; INC LR14 1 ; INC LR1 1 ;;
next_row:
    DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR12 LR12 {{ cr.kpitch }} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
