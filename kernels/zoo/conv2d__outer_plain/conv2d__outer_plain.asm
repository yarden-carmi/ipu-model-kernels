{% set chunks = (in0_d1 + 127) // 128 %}
{% set pack = [1, 128 // out0_d3] | max %}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
 SET LR3 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 SET LR15 CR0 ;;
channel:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
oy:
 SET LR2 CR0 ;;
ox:
 SET LR4 LR12 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR4 1 ; SET LR5 CR0 ; SET LR14 LR1 ;;
 {{ step('LR14', -padding * in0_d2 * chunks - padding * chunks) }}
ky:
 SET LR6 CR0 ; SET LR9 LR14 ; ADD LR7 LR0 LR5 ;;
 {{ step('LR7', -padding) }}
 BLT.S LR7 CR0 skiprow ;;
 BGE.S LR7 {{ cr.input_hw }}.L skiprow ;;
kx:
 ADD LR8 LR2 LR6 ;;
 {{ step('LR8', -padding) }}
 BLT.S LR8 CR0 skiptap ;;
 BGE.S LR8 {{ cr.input_hw }}.H skiptap ;;
 {% for chunk in range(chunks) %}
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR4 1 ; INC LR9 {{ (in0_d2 - 1) * chunks + 1 if loop.last and (in0_d2 - 1) * chunks + 1 <= 255 else 1 }} ;;
 {% endfor %}
 {% if (in0_d2 - 1) * chunks + 1 > 255 %}
 {{ step('LR9', (in0_d2 - 1) * chunks) }}
 {% endif %}
 B nexttap ;;
skiptap:
 {{ step('LR4', 2 * chunks) }}
 {{ step('LR9', in0_d2 * chunks) }}
nexttap:
 INC LR6 1 ;;
 BLT.S LR6 {{ cr.kernel_last }}.L kx ;;
 B nextrow ;;
skiprow:
 {{ step('LR4', 2 * chunks * kw) }}
nextrow:
 {{ step('LR14', chunks) }}
 INC LR5 1 ;;
 BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 INC LR11 1 ; INC LR2 1 ;;
 {{ step('LR1', stride * in0_d2 * chunks) }}
 {% if out0_d3 > 128 %}
 SET LR10 CR0 ; INC LR10 128 ;;
 BNE LR11 LR10 nostore_mid ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR11 CR0 ;;
nostore_mid:
 {% endif %}
 BLT.S LR2 {{ cr.out_width }} ox ;;
 {% if out0_d3 <= 128 %}
 BNE LR11 {{ cr.group_size }}.L nostore ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR11 CR0 ;;
nostore:
 {% else %}
 {% if out0_d3 % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_size }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR11 CR0 ;;
 {% endif %}
 {% endif %}
 ADD LR1 LR1 {{ cr.row_delta }} ; INC LR0 1 ;;
 BLT.S LR0 {{ cr.out_height }} oy ;;
 {% if out0_d3 <= 128 and out0_d2 % pack %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_size }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ;;
 {% endif %}
 {{ step('LR12', 2 * (1 + kh * kw * chunks)) }}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.out_channels }} channel ;;
 HALT ;;
