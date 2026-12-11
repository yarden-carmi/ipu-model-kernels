{% macro planes(scalar, first=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endfor %}
{% endmacro %}
{% macro low(wrap=false) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if wrap %} ; SUB LR3 LR3 LR13 ; INC LR2 1{% endif %} ; BNE LR10 CR0 dot ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR15 {{ cr.rows }} ; SET LR13 CR0 ;;
    INC LR13 128 ; DEC LR5 1 ;;
    SUB LR12 LR13 {{ cr.rem }} ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
dot:
    {# Check the old lane against 128 - rem while advancing it. The low
       plane can then correct the carry and loop in the same word. #}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR6 LR3 ; DEC LR10 1 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR3 LR3 {{ cr.rem }} ; ADD LR2 LR2 {{ cr.step }} ; BLT.S LR3 LR12 nowrap ;;
    {{ low(true) }}
    B dot_done ;;
nowrap:
    {{ low() }}
dot_done:
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR11 1 ;;
    BLT.S LR11 LR13 next_row ;;
    SET LR11 CR0 ; INC LR8 1 ;;
next_row:
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
