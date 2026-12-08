{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 SET LR15 CR0 ;;
{{ step('LR0',-padding) }}
{{ step('LR1',-padding*(in0_d3+1)*chunks) }}
oy:
 SET LR3 CR0 ; SET LR4 CR0 ;;
oc:
 SET LR2 CR0 ; SET LR12 CR0 ;;
 {{ step('LR2',-padding) }}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ox:
 SET LR5 CR0 ; SET LR14 LR1 ; SET LR10 LR4 ;;
 INC LR10 1 ;;
ky:
 ADD LR7 LR0 LR5 ; SET LR6 CR0 ; SET LR9 LR14 ;;
 {% if padding %}BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;{% endif %}
kx:
 {% if padding %}ADD LR8 LR2 LR6 ;;
 BLT.S LR8 CR0 skip_tap ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip_tap ;;{% endif %}
 SET LR11 CR0 ;;
chunk:
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.full }}.L ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.full }}.L ; INC LR10 1 ; INC LR9 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.clast }} chunk ;;
next_tap:
 INC LR6 1 ;; BLT.S LR6 {{ cr.kw }} kx ;;
next_row:
 {{ step('LR14',in0_d3*chunks) }}
 INC LR5 1 ;; BLT.S LR5 {{ cr.kh }} ky ;;
 INC LR12 1 ; INC LR2 {{ stride }} ;
 {{ step('LR1',stride*chunks) }}
 BGE.S LR2 {{ cr.xend }} last_store ;;
 BNE LR12 {{ cr.full }}.H ox ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR12 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B ox ;;
last_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ;;
 {{ step('LR1',-out0_d3*stride*chunks) }}
 {{ step('LR4',1+2*kh*kw*chunks) }}
 INC LR3 1 ;; BLT.S LR3 {{ cr.cout }} oc ;;
 {{ step('LR1',stride*in0_d3*chunks) }}
 INC LR0 {{ stride }} ;; BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
{% if padding %}
skip_tap:
 {{ step('LR10',2*chunks) }}
 {{ step('LR9',chunks) }}
 B next_tap ;;
skip_row:
 {{ step('LR10',2*chunks*kw) }}
 B next_row ;;
{% endif %}
