{% macro mac(first) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 CR1 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 CR0 ;;
    DEC LR9 1 ; INC LR12 60 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;;
reduce:
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ;;
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 2 ; BGT.S LR12 CR1 reduce ;;
    {{ mac(false) }} INC LR15 1 ; BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.s0_m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    ADD LR3 LR3 {{ cr.headstep }} ;;
    INC LR2 64 ; SET LR11 CR0 ; INC LR11 128 ;;
    BLT.S LR2 LR11 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR10 1 ; B tile ;;
done:
    HALT ;;
