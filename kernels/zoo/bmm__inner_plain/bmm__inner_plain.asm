{# Stream B rows while selecting successive K lanes from A. #}
{% macro mac(first) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ;;
row:
    SET LR7 CR0 ;;
tile:
    ADD LR9 LR3 LR7 ; SET LR11 LR1 ; SET LR12 {{ cr.k }} ;;
    SET LR15 CR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
reduce:
    INC.MODP2 LR15 CR1 7 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    BNE LR15 CR0 loaded ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
loaded:
    {{ mac(false) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 reduce ;;
store:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR3 LR3 {{ cr.bstep }} ; B batch ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
