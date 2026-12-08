{% set capacity = [in0_d3, 98 // [98, in0_d2] | min] | min %}
{% set pack = [1, capacity * (1 - [1, in0_d3 % capacity] | min), 2 * (1 - in0_d3 % 2) * [1, 64 // in0_d2] | min] | max %}
{% set count = in0_d3 // pack %}
{% macro reduce_row(first, load_next) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR5 {{ cr.active }}.L {% if load_next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
 SET LR4 CR0 ;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if count <= 32 %}
{% for i in range(count) %}
 {{ reduce_row(i == 0, not loop.last) }}
{% endfor %}
{% else %}
 BEQ LR4 {{ cr.spatialm1 }} single ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.active }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR4 CR1 ;;
 BEQ LR4 {{ cr.spatialm1 }} last ;;
spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.active }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.spatialm2 }} spatial ;;
last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.active }}.L ;;
 BEQ CR0 CR0 advance ;;
single:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.active }}.L ;;
advance:
{% endif %}
 INC LR1 1 ;;
 INC LR3 1 ; INC LR5 1 ;;
 BEQ LR3 {{ cr.out0_d1 }} final ;;
 BLT.S LR5 {{ cr.lanes }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 INC LR6 1 ; SET LR5 CR0 ;;
 BEQ CR0 CR0 channel ;;
final:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 HALT ;;
