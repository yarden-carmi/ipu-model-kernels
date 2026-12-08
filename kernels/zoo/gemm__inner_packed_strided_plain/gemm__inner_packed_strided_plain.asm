{# Walk the merged logical view in physical row-major order. #}
{% macro planes(scalar, first=false, advance=false) %}
{% for p in range(4) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %}{% if p < 3 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ; INC LR4 1{% if advance and p == 3 %} ; INC LR3 1 ; DEC LR10 1 ; BNE LR3 {{ cr.width }} no_wrap{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ; SET LR15 {{ cr.rows }} ;;
    SET LR14 {{ cr.headsize }} ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
    SET LR12 LR14 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
dot:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('LR3', advance=true) }}
    SET LR3 CR0 ; INC LR11 1 ;;
no_wrap:
    DEC LR12 1 ; BNE LR12 CR1 head_ok ;;
    SET LR12 {{ cr.headsize }} ; BEQ LR3 CR0 head_ok ;;
    SET LR3 CR0 ; INC LR11 1 ;;
head_ok:
    LD.MULT R0 LR11 {{ cr.in0 }} ; BNE LR10 CR0 dot ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
    SET LR14 LR12 ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
