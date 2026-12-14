 {# Walk each runtime-sized row in 128-lane chunks, reusing cyclic slot zero.
    Both operands of the square use qf_in0 from this call, not a fixed
    significand width. The store uses qf_out0 and the runtime row tail. #}
 {% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 {% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.in0_d0 }} ;;
outer:
 SET LR3 {{ cr.width }} ;;
inner:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
  BNE LR3 CR1 full_store ;;
  {{ store(cr.tail) }}
  BEQ CR0 CR0 stored ;;
full_store:
  {{ store(cr.full) }}
stored:
 INC LR1 1 ; DEC LR3 1 ;;
 BNE LR3 CR0 inner ;;
 DEC LR2 1 ;;
 BNE LR2 CR0 outer ;;
 HALT ;;
