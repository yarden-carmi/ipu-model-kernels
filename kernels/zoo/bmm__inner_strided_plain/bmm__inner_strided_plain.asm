{# Hold a key in R0 and stream query rows directly into one cyclic slot.
   LR2 selects the head's slice of that slot; LR8 is the output lane. #}
{% macro dot(prefetch) %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.widths }}.L ; INC LR8 1 ;
    {% if prefetch %} ADD LR7 LR7 {{ cr.atile }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; BLT.S LR8 {{ cr.penultimate }} query
    {% else %} LD.MULT R1 LR6 {{ cr.bias }} {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.heads }} ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
head:
    SET LR6 LR4 ; SET LR9 {{ cr.s0_n }} ;;
column:
    SET LR7 LR1 ; SET LR8 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    DEC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% if s0_m > 1 %}
query:
    {{ dot(true) }}
{% endif %}
    {{ dot(false) }}
    MULT.VE LR11 CR1 0 LR0 {{ cr.widths }}.H {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR3 1 ; DEC LR9 1 ;;
    ADD LR6 LR6 {{ cr.heads }} ; BNE LR9 CR0 column ;;
    INC LR4 1 ; DEC LR5 1 ; ADD LR2 LR2 {{ cr.s0_k }} ;;
    BEQ LR5 CR0 done ;;
    BLT.S LR2 LR11 head ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
