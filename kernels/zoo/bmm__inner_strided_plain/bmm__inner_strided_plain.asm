{# One output row contains all query positions for a fixed head and key. #}
{% macro dot() -%}
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.dot }}.L
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
head:
    ADD LR5 LR1 {{ cr.headstep }} ;;
    DEC LR5 1 ;;
column:
    SET LR6 LR4 ; SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT R1 LR1 {{ cr.bias }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.VE {{ lr.limit }} CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD.FIRST ; DEC LR7 1 ; ADD LR6 LR6 {{ cr.arows }} ;;
{% if s0_m > 1 %}
query:
    {{ dot() }} ; INC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    ADD LR6 LR6 {{ cr.arows }} ; BLT.S LR7 {{ lr.rowlast }} query ;;
{% endif %}
    {{ dot() }} ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BNE LR1 LR5 column ;;
    ADD LR3 LR3 {{ cr.s0_k }} ; INC LR2 1 ;;
    BEQ LR2 {{ cr.groups }} finish ;;
    BLT.S LR3 {{ lr.limit }} head ;;
    DEC LR3 128 ; INC LR4 1 ; B head ;;
finish:
    HALT ;;
