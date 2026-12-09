{% macro row(ds) %}
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.in0_d0 }} ;;
 SET LR4 CR0 ;;
 DEC LR4 1 ;;
outer:
 SET LR3 {{ cr.fullchunks }} ;;
 BEQ LR3 CR0 last ;;
inner:
 {{ row(cr.full ~ '.L') }}
 DEC LR3 1 ; BNE LR3 CR1 inner ;;
last:
 {{ row(cr.tail ~ '.L') }}
 DEC LR2 1 ; BNE LR2 CR1 outer ;;
 HALT ;;
