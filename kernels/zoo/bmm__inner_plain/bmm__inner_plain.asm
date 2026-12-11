{# A packed RHS row supplies two successive K terms. The upper result
   half is never stored, so the second term can read from slot + 64. #}
{% macro mac(rhs, first=false) -%}
    MULT.RC.VE {{ rhs }} LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
    INC LR10 64 ;;
batch:
    SET LR4 CR0 ;;
row:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 {{ cr.k }} ; BEQ {{ cr.limit128 }}.H CR0 aligned ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    {{ mac('LR8', true) }} DEC LR9 1 ;;
    BEQ LR9 CR0 store ;;
inner:
    INC LR7 1 ; INC LR8 64 ; BLT.S LR7 {{ cr.limit127 }}.L a_ready ;;
    SET LR7 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
a_ready:
    BLT.S LR8 {{ cr.limit128 }}.L b_ready ;;
    SET LR8 CR0 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
b_ready:
    {{ mac('LR8') }} DEC LR9 1 ; BNE LR9 CR1 inner ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.achunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.m }} row ;;
    ADD LR3 LR3 {{ cr.brows }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.b }} batch ;;
    HALT ;;

aligned:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR5 1 ;;
    {{ mac('LR0', true) }} B aligned_odd ;;
aligned_chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR5 1 ; DEC LR7 1 ;;
aligned_even:
    {{ mac('LR0') }} INC LR7 1 ;;
aligned_odd:
    {{ mac('LR10') }} LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; INC LR6 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.limit127 }}.H aligned_even ;;
    {# The final pair consumes the prefetched row without loading past it. #}
    {{ mac('LR0') }} INC LR7 1 ;;
    {{ mac('LR10') }} INC LR7 1 ; INC LR6 1 ; DEC LR9 128 ; BLT.S {{ cr.limit128 }}.L LR9 aligned_chunk ;;
    B store ;;
