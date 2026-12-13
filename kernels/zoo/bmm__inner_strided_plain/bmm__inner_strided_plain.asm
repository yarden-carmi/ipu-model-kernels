{# The first cyclic slot supplies zero padding for the shifted RHS window. #}
{% macro mac(slot, scalar, first=false) -%}
    MULT.RC.VE {{ slot }} {{ scalar }} {{ 0 if slot == 'LR10' else 1 }} LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 {{ lr.limit }} ; SET LR11 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
    INC LR11 {{ 128-s0_n }} ; LD.MASK LR0 {{ cr.masks }} ;;
head:
    ADD LR13 LR1 {{ cr.s0_k }} ; SET LR6 LR4 ; SET LR7 {{ lr.rowlast }} ;;
    DEC LR13 1 ;;
pair:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR8 LR1 ; SET LR9 LR5 ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.arows }} ; ADD LR12 LR5 LR10 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR10 ; ADD LR6 LR6 {{ cr.arows }} ;;
    {{ mac('LR10','LR9',true) }} ; INC LR8 1 ;;
    {{ mac('LR11','LR12') }} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR10 ;;
kloop:
    {{ mac('LR10','LR9') }} ; INC LR9 1 ; INC LR8 1 ;;
    {{ mac('LR11','LR12') }} ; INC LR12 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR10 ; BLT.S LR8 LR13 kloop ;;
    {{ mac('LR10','LR9') }} ; INC LR9 1 ;;
    {{ mac('LR11','LR12') }} ; INC LR12 1 ; LD.MULT R1 LR2 {{ cr.bias }} ;;
    MULT.VE LR10 CR1 2 LR0 {{ cr.tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; DEC LR7 1 ; BNE LR7 CR1 next_pair ;;
    INC LR2 1 ; ADD LR1 LR1 {{ cr.s0_k }} ; INC LR3 1 ;;
    BEQ LR3 {{ lr.groups }} finish ; ADD LR5 LR5 {{ cr.s0_k }} ;;
    BLT.S LR5 LR10 head ;;
    DEC LR5 128 ; INC LR4 1 ; B head ;;
next_pair:
    INC LR2 1 ; B pair ;;
finish:
    HALT ;;
