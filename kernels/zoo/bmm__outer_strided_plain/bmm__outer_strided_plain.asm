{# Advance each pointer in the word that loads the other operand: a load
   sees LR writes in its own word. The branch sees the old trip count. #}
{% macro mac(first, next_query) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
    {% if next_query %}LD.MULT R0 LR9 {{ cr.in0 }} ;{% endif %}
    DEC LR11 1 ; ADD LR10 LR10 LR12 ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.keyoffset }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR8 CR0 ;;
tile:
    ADD LR9 LR1 LR6 ; ADD LR10 LR2 LR8 ;;
key_ready:
    SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.arows }} ; BEQ LR11 CR0 single ;;
    {{ mac(true, true) }} BEQ LR11 CR1 last ;;
reduce:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.arows }} ;;
    {{ mac(false, true) }} BNE LR11 CR1 reduce ;;
last:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    {{ mac(false, false) }} ;;
store:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.m }} next_head ;;
    BLT.S LR7 LR13 row ;;
    SET LR7 CR0 ; INC LR6 1 ; B row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
next_head:
    SET LR3 CR0 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 LR15 ; B head ;;
done:
    HALT ;;
single:
    {{ mac(true, false) }} B store ;;
