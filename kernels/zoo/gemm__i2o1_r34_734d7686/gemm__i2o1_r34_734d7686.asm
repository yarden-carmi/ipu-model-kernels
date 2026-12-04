{% set chunks = (k + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro mac(prefetch) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;; INC LR6 2 ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1
{%- endmacro %}

# Control compares the old index; MULT uses the incremented index.
# The loop feeds K-1 weights, and the drain uses a fixed final lane index.
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.m }} ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR12 1 ;;
    SET LR7 LR12 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR9 {{ cr.km1 }} ;;
    BEQ LR9 CR0 k_final ;;
k_loop:
    {{ mac(true) }} ; DEC LR9 1 ; BNE LR9 CR1 k_loop ;;
k_final:
    {{ mac(false) }}{% if n % 128 == 0 %} ; {{ store(cr.full) }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile{% endif %} ;;
{% if n % 128 %}
    BEQ LR11 CR1 tail ;;
    {{ store(cr.full) }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    B next_row ;;
tail:
    {{ store(cr.tail) }} ;;
next_row:
{% endif %}
    INC LR3 1 ; DEC LR8 1 ; BNE LR3 {{ cr.fullcount }} row ;;
    SET LR3 CR0 ; INC LR5 1 ; BNE LR8 CR0 row ;;
    HALT ;;
