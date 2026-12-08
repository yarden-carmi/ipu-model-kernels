{# A has rows along lanes; B has columns along lanes.  Keeping output rows
   in the same lane order avoids a transpose after the reduction. #}
{% macro mac(first) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
column:
    SET LR10 CR0 ;;
chunk:
    ADD LR11 LR1 LR10 ; ADD LR9 LR3 LR7 ; SET LR12 {{ cr.k }} ;;
    SET LR15 LR8 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; BEQ LR12 CR1 single ;;
    {{ mac(true) }} LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
reduce:
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; ADD LR11 LR11 {{ cr.achunks }} ; BEQ LR12 CR1 last ;;
    {{ mac(false) }} LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; B reduce ;;
last:
    {{ mac(false) }} B store ;;
single:
    {{ mac(true) }} ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.achunks }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR6 1 ; INC.MODP2 LR8 CR1 7 ;;
    BEQ LR6 {{ cr.n }} next_batch ;;
    BNE LR8 CR0 column ;;
    INC LR7 1 ; B column ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B chunk ;;
next_batch:
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.astep }} ; ADD LR3 LR3 {{ cr.bstep }} ; B batch ;;
done:
    HALT ;;
