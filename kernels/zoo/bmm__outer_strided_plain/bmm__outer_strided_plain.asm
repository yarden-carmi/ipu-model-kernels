{# The heads view walks consecutive K rows per query and consecutive
   queries per head. The A lane selects the outer batch. Only one load
   fits in a word: stream A between MACs and prefetch B in each MAC. #}
{% macro mac(first=false, next=false) -%}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
    {% if next %}ADD LR8 LR8 {{ cr.tiles }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;{% endif %}
{%- endmacro %}
{% macro write(half) -%}
    INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR4 1 ; SET LR12 {{ cr.out0_d1 }} ; SET LR13 {{ cr.b }} ;;
head:
    SET LR11 LR1 ; SET LR3 {{ cr.m }} ;;
row:
    SET LR6 LR5 ; SET LR14 {{ cr.tiles }} ;;
tile:
    SET LR7 LR11 ; SET LR8 LR6 ; SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; BEQ LR9 CR1 single ;;
    {{ mac(true, true) }} DEC LR9 2 ;;
    BEQ LR9 CR0 last_load ;;
inner:
    ADD LR7 LR7 {{ lr.astep }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ mac(false, true) }} DEC LR9 1 ; BNE LR9 CR1 inner ;;
last_load:
    ADD LR7 LR7 {{ lr.astep }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ mac() }} B store ;;
single:
    {{ mac(true) }} ;;
store:
    BEQ LR14 CR1 tail ;;
    {{ write('L') }} INC LR6 1 ; DEC LR14 1 ; B tile ;;
tail:
    {{ write('H') }} ADD LR11 LR11 {{ cr.amstep }} ; DEC LR3 1 ; BNE LR3 CR1 row ;;
    ADD LR5 LR5 {{ cr.bstep }} ; DEC LR13 1 ; BEQ LR13 CR1 done ;;
    DEC LR12 1 ; BEQ LR12 CR1 outer ;;
    SET LR1 LR11 ; B head ;;
outer:
    INC.MODP2 LR2 CR1 7 ; SET LR12 {{ cr.out0_d1 }} ;;
    BNE LR2 CR0 outer_ready ;;
    INC LR15 1 ;;
outer_ready:
    SET LR1 LR15 ; B head ;;
done:
    HALT ;;
