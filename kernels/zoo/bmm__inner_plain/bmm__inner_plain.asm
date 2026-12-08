{# Stream feature rows from both operands; A supplies the selected query lane. #}
{% macro mac(first) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR2 CR0 ;;
    INC LR2 128 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    SET LR11 LR7 ; ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    SET LR13 LR12 ; SET LR15 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    INC LR11 1 ; DEC LR15 1 ; BLE.S LR13 LR2 chunk_ready ;;
    SET LR13 LR2 ;;
chunk_ready:
    SUB LR12 LR12 LR13 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    BLE.S LR13 CR1 chunk_last ;;
    DEC LR13 1 ; BLE.S LR13 CR1 chunk_penultimate ;;
    DEC LR13 1 ;;
reduce:
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR15 1 ; DEC LR13 1 ; ADD LR9 LR9 {{ cr.tiles }} ; BGT.S LR13 CR1 reduce ;;
chunk_penultimate:
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ;;
chunk_last:
    {{ mac(false) }} INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; BNE LR12 CR0 chunk ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.m }} next_row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.astep }} ; ADD LR3 LR3 {{ cr.bstep }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; SET LR6 CR0 ; B head ;;
next_row:
    ADD LR7 LR7 {{ cr.arows }} ; B row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
