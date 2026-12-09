{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
 SET LR15 CR0 ;;
oc:
 SET LR2 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
 SET LR6 CR0 ;;
 {{ step('LR2',-padding) }}
  {{ step('LR1',-padding*(in0_d2+1)*chunks) }}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ox:
 SET LR0 CR0 ; SET LR14 LR1 ;;
 {{ step('LR0',-padding) }}
oy:
 SET LR5 CR0 ; SET LR10 LR4 ;;
 INC LR10 1 ;;
ky:
 ADD LR7 LR2 LR5 ; SET LR9 LR14 ;;
 {% if padding %}BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;{% endif %}
 {% for tap in range(kw) %}
 {% if padding %}SET LR8 LR0 ;;
 {{ step('LR8',tap) }}
 BLT.S LR8 CR0 skip_tap_{{tap}} ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip_tap_{{tap}} ;;{% endif %}
  {% if kw * chunks > 40 and chunks > 1 %}SET LR11 CR0 ;;
chunk_{{tap}}:
  {% endif %}
  {% for chunk in range(chunks if kw * chunks <= 40 else 1) %}
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ; INC LR9 1 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.full }}.L ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
   MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.full }}.L ; INC LR10 1 {% if kw * chunks > 40 and chunks > 1 %}; INC LR11 1 ; BLT.S LR11 {{ cr.clast }} chunk_{{tap}}{% endif %} ;;
  {% endfor %}
  {{ step('LR9',(in0_d2-1)*chunks) }}
  {% if padding and not loop.last %}next_tap_{{tap}}:{% endif %}
 {% endfor %}
next_row:
  {{ step('LR14',chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.khlast }} ky ;;
 INC LR12 1 ; INC LR0 {{ stride }} ;;
 BNE LR12 {{ cr.full }}.H no_full_store ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR12 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
no_full_store:
  {{ step('LR14',-kh*chunks+stride*in0_d2*chunks) }}
 BLT.S LR0 {{ cr.xend }} oy ;;
 SET LR8 CR0 ; INC LR6 1 ;;
 {{ step('LR8',pack) }}
 BNE LR6 LR8 end_column ;;
 SET LR6 CR0 ; BEQ LR12 CR0 end_column ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR12 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
  MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
end_column:
 INC LR2 {{ stride }} ;;
  {{ step('LR1',stride*chunks) }}
 BLT.S LR2 {{ cr.yend }} ox ;;
 BEQ LR12 CR0 next_oc ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ;;
next_oc:
 {% set missing = ((pack * out0_d3 + 127) // 128) - (((((out0_d2 - 1) % pack) + 1) * out0_d3 + 127) // 128) %}
 {% if missing > 0 %}
 SET LR8 CR0 ; SET LR9 CR0 ;;
 {{ step('LR9',missing) }}
 zero_padding:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; INC LR8 1 ;;
 BLT.S LR8 LR9 zero_padding ;;
 {% endif %}
  {{ step('LR4',1+2*kh*kw*chunks) }}
 INC LR3 1 ;; BLT.S LR3 {{ cr.cout }} oc ;;
 HALT ;;
 {% if padding %}
 {% for tap in range(kw) %}
skip_tap_{{tap}}:
 {{ step('LR10',2*chunks) }}
  {{ step('LR9',in0_d2*chunks) }}
 B {{ 'next_row' if loop.last else 'next_tap_' ~ tap }} ;;
 {% endfor %}
skip_row:
 {{ step('LR10',2*chunks*kw) }}
 B next_row ;;
{% endif %}
