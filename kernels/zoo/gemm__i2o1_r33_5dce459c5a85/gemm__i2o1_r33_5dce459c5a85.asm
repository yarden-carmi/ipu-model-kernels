{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_weight(slot) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro initialize() %}
{% if bias %}
    SET LR6 LR14 ; LD.MULT R1 LR14 {{ cr.b }} ;;
{% for p in range(2) %}
    MULT.VE {{ 'LR0' if p % 2 else 'LR1' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p == 0 %}.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% macro three_chunks(repeat) %}
    {{ product('LR0', 'R0') }} ; INC LR2 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    {{ product('LR1', 'R0') }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    {{ product('LR8', 'R0') }} ; DEC LR13 1{% if repeat %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR2 LR6 fast_position{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    DEC LR7 1 ; ADD LR8 LR1 LR1 ;;
fast_batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
fast_feature:
    SET LR3 LR5 ; SET LR13 {{ cr.out0_d1 }} ; SET LR4 LR10 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; DEC LR3 1 ;;
    {{ load_weight('LR1') }} ;;
    {{ load_weight('LR8') }} ;;
fast_tile:
    {{ initialize() }}
    SET LR6 LR1 ; SET LR2 CR0 ; BLT.S LR1 LR13 fast_bound ;;
    SET LR6 LR13 ;;
fast_bound:
    DEC LR6 2 ; DEC LR2 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    BEQ LR2 LR6 fast_drain ;;
fast_position:
    {{ three_chunks(true) }}
fast_drain:
    {{ three_chunks(false) }}
    BEQ LR13 CR0 fast_last_tile ;;
    {{ store(cr.full) }}
    B fast_tile ;;
fast_last_tile:
    {{ store(cr.tail) }}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ;;
    BNE LR11 CR0 fast_feature ;;
    SET LR5 LR3 ; DEC LR9 1 ;;
    INC LR5 1 ; BNE LR9 CR0 fast_batch ;;
    HALT ;;
