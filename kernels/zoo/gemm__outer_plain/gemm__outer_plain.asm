{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 INC LR5 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
 SET LR10 {{ cr.rows }} ; SET LR12 CR0 ; SET LR13 {{ cr.in0_d1 }} ;;
 SET LR14 CR0 ;;
row:
 SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
 DEC LR4 1 ;;
 {{ load() }} ;;
tile:
 SET LR2 LR8 ; SET LR9 {{ cr.k }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load() }} ;;
dot:
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR9 1 ;;
 BNE LR9 CR0 dot ;;
 DEC LR6 1 ;;
 BEQ LR6 CR0 last_tile ;;
 {{ store(cr.full) }}
 B tile ;;
last_tile:
 {{ store(cr.tail) }}
 DEC LR10 1 ;;
 BEQ LR10 CR0 done ;;
 INC LR12 1 ; INC LR14 1 ; DEC LR13 1 ;;
 BEQ LR13 CR0 next_batch ;;
 SET LR1 CR0 ;;
 INC LR1 128 ;;
 BLT.S LR14 LR1 row ;;
 SET LR14 CR0 ; DEC LR12 128 ; INC LR8 1 ; B row ;;
next_batch:
 SET LR13 {{ cr.in0_d1 }} ; SET LR14 CR0 ; SET LR12 CR0 ;;
 ADD LR8 LR8 {{ cr.batchstride }} ;;
 {# LR8 already advanced by completed lane tiles. #}
 {% if in0_d1 > 128 %}DEC LR8 {{ (in0_d1 - 1) // 128 }} ;;{% endif %}
 B row ;;
done:
 HALT ;;
