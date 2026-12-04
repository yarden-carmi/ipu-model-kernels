{% macro initialize() %}
{% if bias %}
    LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
{% for p in range(4) %}
    MULT.VE {{ 'LR1' if p % 2 else 'LR0' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p == 0 %}.FIRST{% endif %}{% if p < 3 %} ; LD.MULT R{{ (p+1) % 2 }} LR6 {{ cr.b }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.rows }} ;;
    SET LR11 LR1 ; DEC LR7 1 ; DEC LR5 1 ;;
    INC LR11 126 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR13 {{ cr.tiles }} ;;
    DEC LR4 1 ; DEC LR6 1 ;;
tile:
    {{ initialize() }}
    SET LR3 LR5 ; SET LR8 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
chunk:
    LD.MULT R1 LR3 {{ cr.in0 }} ; INC LR3 1 ; SET LR2 LR1 ;;
scalar:
    {# Two scalars per trip keep the alternating weight slots aligned. #}
{% for p in range(6) %}
    MULT.RC.VE {{ 'LR1' if p % 2 else 'LR0' }} LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} {{ 'LR0' if p % 2 else 'LR1' }} ; INC LR4 1{% if p % 3 == 2 %} ; INC LR2 1{% endif %}{% if p == 5 %} ; BLT.S LR2 LR11 scalar{% endif %} ;;
{% endfor %}
    DEC LR8 1 ;;
    BNE LR8 CR0 chunk ;;
    DEC LR13 1 ;;
    BEQ LR13 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR5 LR5 {{ cr.chunks }} ; DEC LR9 1 ;;
    BNE LR9 CR0 row ;;
    HALT ;;
