{% macro dot(query, dest) -%}
    MULT.RC.VV {{ query }} R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ dest }} {{ cr.dot }}.L ; INC {{ dest }} 1
{%- endmacro %}
{# Reduce two queries against each streamed key. Scatter the sums directly
   into the two halves of the packed output, without a scratch transpose. #}
    SET LR12 {{ cr.s0_b }} ; INC LR13 128 ; INC LR14 128 ;;
    DEC LR15 1 ;;
head:
    SET LR3 LR1 ; SET LR4 {{ cr.s0_m }} ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
pair:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR5 LR3 {{ cr.arows }} ; SET LR6 LR9 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR14 ; ADD LR3 LR5 {{ cr.arows }} ; SUB LR8 LR10 CR1 ; DEC LR4 2 ;;
column:
    {{ dot('LR2', 'LR7') }} ; BEQ LR7 {{ cr.last }} final_column ;;
    {{ dot('LR13', 'LR8') }} ; LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR6 1 ; B column ;;
final_column:
    {{ dot('LR13', 'LR8') }} ; LD.MULT R1 LR15 {{ cr.bias }} ; SET LR7 CR0 ; INC LR15 1 ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_bias }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; LD.MULT R0 LR9 {{ cr.in1 }} ; BNE LR4 CR0 pair ;;
    ADD LR9 LR9 LR10 ; ADD LR2 LR2 LR11 ; DEC LR12 1 ;;
    BEQ LR12 CR0 done ;;
    BLT.S LR2 LR14 next_head ;;
    DEC LR2 128 ; INC LR1 1 ;;
next_head:
    ADD LR13 LR2 LR14 ; B head ;;
done:
    HALT ;;
