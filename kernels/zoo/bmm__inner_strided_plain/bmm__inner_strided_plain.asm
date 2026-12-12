{% set full = cr.ds ~ '.L' %}
{% set tail = cr.ds ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR14 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro next_b() -%}
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; ADD LR5 LR5 {{ cr.tiles }} ;
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ oq }} {{ cr.out0 }} LR2 ; INC LR2 1 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.s0_b }} ; SET LR10 CR0 ; DEC LR2 1 ;;
batch:
    SET LR9 {{ cr.out0_d1 }} ; SET LR11 LR10 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
head:
    SET LR13 LR11 ; SET LR6 {{ cr.s0_m }} ; ADD LR15 LR12 CR1 ;;
    INC LR15 {{ s0_k - 4 }} ;;
row:
    LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR4 CR0 ;;
tile:
    ADD LR5 LR1 LR4 ; SET LR14 LR12 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} {{ next_b() }} INC LR14 1 ;;
reduce:
    {{ mac() }} {{ next_b() }} INC LR14 1 ; BLT.S LR14 LR15 reduce ;;
    {{ mac() }} {{ next_b() }} INC LR14 1 ;;
    {{ mac() }} ACTIVATE.QUANTIZE identity {{ full }} {{ oq }} {{ cr.tmp }} LR0 ; INC LR4 1 ; INC LR14 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ full }} {{ oq }} ; ACC.ADD.FIRST ; BLT.S LR4 {{ cr.tiles }} more ;;
    {{ store(tail) }} ADD LR13 LR13 {{ cr.astep }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    ADD LR1 LR1 LR8 ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    DEC LR9 1 ; BEQ LR9 CR1 batch_end ;;
    {# Adjacent 64-wide heads alternate between the two halves. #}
    INC LR12 64 ;;
    SET LR14 CR0 ;;
    INC LR14 127 ;;
    BLT.S LR12 LR14 head ;;
    DEC LR12 128 ; INC LR11 1 ; B head ;;
more:
    {{ store(full) }} B tile ;;
batch_end:
    ADD LR10 LR10 LR7 ; B batch ;;
done:
    HALT ;;
