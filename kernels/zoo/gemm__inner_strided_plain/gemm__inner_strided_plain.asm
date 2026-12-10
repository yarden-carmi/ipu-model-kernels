{# Stream each logical K row through the physical [d0,d1,d3,d2] layout. #}
{% set numplanes = 3 %}
{% macro planes(scalar, first=false, advance=false) %}
{% for p in range(numplanes) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %}{% if p < numplanes - 1 or advance %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ; INC LR4 1{% if advance and p == numplanes - 1 %} ; INC LR3 1 ; INC LR1 1{% endif %} ;;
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
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% if in0_d3 == 64 and k % 64 == 0 %}
    SET LR14 CR0 ;;
    INC LR14 63 ;;
{% endif %}
dot:
{% if in0_d3 == 64 and k % 64 == 0 %}
    {% for p in range(numplanes) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if p == numplanes - 1 %} ; INC LR3 1 ; INC LR1 1 ; BLT.S LR1 LR14 dot{% endif %} ;;
    {% endfor %}
    SET LR1 CR0 ; SET LR3 CR0 ; INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} fast_wrap ;;
    ADD LR11 LR11 {{ cr.headstep }} ; B fast_load ;;
fast_wrap:
    SET LR12 CR0 ; SUB LR11 LR11 {{ cr.wrapadjust }} ;;
fast_load:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    SET LR14 CR0 ; DEC LR10 64 ;;
    INC LR14 63 ; BNE LR10 CR0 dot ;;
{% else %}
    {{ planes('LR3', advance=true) }}
    DEC LR10 1 ; BNE LR1 {{ cr.in0_d3 }} step_done ;;
    SET LR1 CR0 ;;
    SET LR3 CR0 ; INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} wrap ;;
    ADD LR11 LR11 {{ cr.headstep }} ; B reload ;;
wrap:
    SET LR12 CR0 ; SUB LR11 LR11 {{ cr.wrapadjust }} ;;
reload:
    BEQ LR10 CR0 step_done ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
step_done:
    BNE LR10 CR0 dot ;;
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
    SET LR2 LR1 ; SET LR7 LR12 ; DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
