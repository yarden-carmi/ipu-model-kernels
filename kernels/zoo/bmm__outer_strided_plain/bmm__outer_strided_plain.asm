{# Stream query feature rows across lanes; broadcast the corresponding key. #}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ;;
    DEC LR3 1 ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
column:
    SET LR6 CR0 ; SET LR7 LR1 ; SET LR8 LR2 ;;
head:
    SET LR9 CR0 ;;
chunk:
    ADD LR10 LR7 LR9 ; ADD LR11 LR8 LR4 ; SET LR12 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.keybase }} ;;
    ADD LR10 LR10 {{ cr.chunks }} ; ADD LR11 LR11 {{ cr.chunks }} ; BEQ LR12 CR1 single ;;
    {{ mac(true) }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; DEC LR12 1 ;;
reduce:
    LD.MULT R0 LR11 {{ cr.keybase }} ; ADD LR10 LR10 {{ cr.chunks }} ; BEQ LR12 CR1 last ;;
    {{ mac() }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR11 LR11 {{ cr.chunks }} ; DEC LR12 1 ; B reduce ;;
last:
    {{ mac() }} ; B store ;;
single:
    {{ mac(true) }} ;;
store:
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.outchunks }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    ADD LR7 LR7 {{ cr.headstep }} ; ADD LR8 LR8 {{ cr.headstep }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    INC LR14 1 ; INC.MODP2 LR5 CR1 7 ;;
    BEQ LR5 CR0 next_key_row ;;
next_column:
    BLT.S LR14 {{ cr.n }} column ;;
    ADD LR1 LR1 {{ cr.groupstep }} ; ADD LR2 LR2 {{ cr.groupstep }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.out0_d0 }} group ;;
    HALT ;;
next_key_row:
    INC LR4 1 ; B next_column ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B chunk ;;
