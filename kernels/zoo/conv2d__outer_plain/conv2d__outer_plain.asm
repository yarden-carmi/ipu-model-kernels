{% macro step(r, n) %}
{% for i in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, n|abs-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro tap(y, x) %}
 SET LR9 LR4 ; SET LR10 LR5 ; SET LR11 LR8 ;;
 {{ step('LR9', y-padding) }}
 {{ step('LR10', x-padding) }}
 BLT.S LR9 CR0 skip_{{ y }}_{{ x }} ;;
 BGE.S LR9 {{ cr.in0_d2 }} skip_{{ y }}_{{ x }} ;;
 BLT.S LR10 CR0 skip_{{ y }}_{{ x }} ;;
 BGE.S LR10 {{ cr.in0_d3 }} skip_{{ y }}_{{ x }} ;;
 {{ step('LR11', ((y-padding)*in0_d3+x-padding)*chunks) }}
 {% for c in range(chunks) %}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR7 1 ; INC LR11 1 ;;
 {% endfor %}
 B end_{{ y }}_{{ x }} ;;
skip_{{ y }}_{{ x }}:
 {{ step('LR7', 2*chunks) }}
end_{{ y }}_{{ x }}:
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR15 CR0 ;;
channel:
 SET LR3 CR0 ; SET LR14 CR0 ;;
tile:
 LD.MULT.CYCLIC LR2 {{ cr.weights }} LR0 ; SET LR8 LR3 ; SET LR4 LR14 ; SET LR6 CR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR13 LR14 ;;
 {{ step('LR13', pack*stride) }}
row:
 SET LR5 CR0 ;;
pixel:
 SET LR7 LR2 ;;
 INC LR7 1 ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
 {{ step('LR8', stride*chunks) }}
 INC LR6 1 ; INC LR5 {{ stride }} ;;
 BLT.S LR5 {{ cr.xend }} pixel ;;
 {{ step('LR8', stride*(in0_d3-out0_d3)*chunks) }}
 INC LR4 {{ stride }} ;;
 BLT.S LR4 LR13 row ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; SET LR3 LR8 ; SET LR14 LR4 ;;
 BLT.S LR14 {{ cr.y_end }} tile ;;
 {{ step('LR2', 1+2*kh*kw*chunks) }}
 INC LR15 1 ;;
 BLT.S LR15 {{ cr.out0_d1 }} channel ;;
 HALT ;;
