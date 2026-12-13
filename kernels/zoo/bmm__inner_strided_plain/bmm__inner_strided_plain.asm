{# Keep A in R0 and stream B through the cyclic slot, one row ahead. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ; SET LR12 {{ cr.s0_b }} ;;
head:
    SET LR7 LR1 ; SET LR11 {{ cr.s0_m }} ;;
row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR8 LR2 ; SET LR9 LR3 ; SET LR10 {{ cr.s0_k }} ;;
    DEC LR8 1 ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; DEC LR10 1 ;;
    BEQ LR10 CR0 single ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; INC LR8 1 ; DEC LR10 1 ;;
    BEQ LR10 CR0 last ;;
reduce:
    {{ mac() }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; INC LR8 1 ; DEC LR10 1 ; BGT.S LR10 CR1 reduce ;;
last:
    {{ mac() }} INC LR8 1 ; B finish ;;
single:
    {{ mac(true) }} INC LR8 1 ;;
finish:
    LD.MULT R1 LR4 {{ cr.bias }} ; SET LR5 LR6 ;;
    MULT.VE LR5 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 {{ cr.arows }} ; DEC LR11 1 ;;
    INC LR4 1 ; BGT.S LR11 CR0 row ;;
    ADD LR3 LR3 {{ cr.s0_k }} ; ADD LR2 LR2 {{ cr.s0_k }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 done ;;
    BLT.S LR2 LR6 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
