{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
 {{ step('LR0', -s0_padding) }}
 {{ step('LR1', -s0_padding * (in0_d3 + 1) * chunks) }}
oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -s0_padding) }}
ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
ky:
 SET LR6 CR0 ; SET LR9 LR14 ; ADD LR7 LR0 LR5 ;;
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
kx:
 ADD LR8 LR2 LR6 ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 {% if chunks > 1 %}SET LR7 CR0 ; INC LR7 {{ chunks }} ;;
chunk:{% endif %}
 {% if chunks > 1 and in0_d1 % 128 != 0 %}
 SET LR10 {{ cr.panel_tail }}.H ; BEQ LR7 CR1 chunk_load ;;
 SET LR10 CR0 ; INC LR10 128 ;;
chunk_load:
 {% else %}SET LR10 {{ cr.panel_tail }}.H ;;{% endif %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ;;
 DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
channels:
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR11 1 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR11 LR10 channels ;;
 {% if chunks > 1 %}DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 chunk ;;{% endif %}
next:
 INC LR6 1 {% if chunks == 1 %}; INC LR9 1{% endif %} ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;
next_row:
 {{ step('LR14', in0_d3 * chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 LD.MULT R0 LR13 {{ cr.in1 }} ; SET LR10 CR0 ;;
 MULT.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR10 {{ (out0_d1 + 127) // 128 }} ;;
 BLT.S LR3 LR10 fullstore ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B advance ;;
fullstore:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B block ;;
advance:
 {{ step('LR1', s0_stride * chunks) }}
 INC LR2 {{ s0_stride }} ;;
 BLT.S LR2 {{ cr.xend }} ox ;;
 {{ step('LR1', chunks * s0_stride * (in0_d3 - out0_d3)) }}
 INC LR0 {{ s0_stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
skip:
 ADD LR4 LR4 {{ cr.panel_tail }}.L {% if chunks > 1 %}; INC LR9 {{ chunks }}{% endif %} ; B next ;;
skip_row:
 {% for x in range(s0_kw) %}ADD LR4 LR4 {{ cr.panel_tail }}.L ;;{% endfor %}
 B next_row ;;
