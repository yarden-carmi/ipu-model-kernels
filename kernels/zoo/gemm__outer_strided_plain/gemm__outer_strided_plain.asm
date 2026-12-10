{# Stream each logical K row through the physical [d0,d1,d3,d2] layout. #}
{% macro planes(scalar, first=false, advance=false, prefetch=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %}{% if p < 1 or advance or prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ; INC LR4 1{% if prefetch and p == 1 %} ; ADD LR11 LR11 {{ cr.pitch }}{% endif %}{% if advance and p == 1 %} ; ADD LR11 LR11 {{ cr.pitch }} ; INC LR1 1 ; BNE LR1 {{ cr.width }} step_done{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR15 {{ cr.rows }} ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
    SET LR1 LR2 ; SET LR12 LR7 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
dot:
{% if in0_d3 == 64 and k % 64 == 0 %}
{% for block in range(4) %}
{% for j in range(16) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR10 1 ;;
    {{ planes('LR3', prefetch=true) }}
{% endfor %}
{% endfor %}
    SUB LR11 LR11 {{ cr.headstep }} ; INC LR3 1 ; INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} head_wrap ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BNE LR3 LR14 step_done ;;
    SET LR3 CR0 ; INC LR11 1 ; B step_done ;;
{% else %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR10 1 ;;
    {{ planes('LR3', advance=true) }}
    SET LR1 CR0 ; SUB LR11 LR11 {{ cr.headstep }} ; INC LR3 1 ;;
    INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} head_wrap ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BNE LR3 LR14 step_done ;;
    SET LR3 CR0 ; INC LR11 1 ; B step_done ;;
{% endif %}
head_wrap:
    SET LR12 CR0 ; SET LR3 CR0 ; ADD LR11 LR11 {{ cr.headstep }} ;;
    SUB LR11 LR11 {{ cr.pitch }} ;;
    INC LR11 1 ;;
step_done:
    BNE LR10 CR0 dot ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
    SET LR2 LR1 ; SET LR7 LR12 ; DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
