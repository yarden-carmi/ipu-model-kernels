{% set packed = cout <= 64 %}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
 {{ step('LR0', -padding) }}
oy:
 {% if packed %}SET LR14 CR0 ;;{% endif %}
 SET LR1 CR0 ;;
 {{ step('LR1', -padding) }}
ox:
 SET LR2 CR0 ; SET LR3 CR0 ;;
 {% if packed %}
 BEQ LR14 CR0 block ;;
 {{ step('LR3', 3 + 3 * kh * kw * cin) }}
 {% endif %}
block:
 SET LR4 LR3 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% if packed %}BNE LR14 CR0 bias_add ;;{% endif %}
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 {% if packed %}B bias_done ;;
bias_add:
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
bias_done:{% endif %}
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; SET LR5 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
ky:
 ADD LR7 LR0 LR5 ; SET LR6 CR0 ;;
kx:
 ADD LR8 LR1 LR6 ;;
 BLT.S LR7 CR0 skip ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 SET LR9 CR0 ; SET LR11 LR7 ;;
 {% if in0_d2 > 128 %}
 SET LR12 CR0 ;; INC LR12 128 ;;
height_chunk:
 BLT.S LR11 LR12 height_done ;;
 DEC LR11 128 ; INC LR9 1 ; B height_chunk ;;
height_done:
 {% endif %}
 {% for i in range((in0_d2 + 127) // 128) %}ADD LR9 LR9 LR8 ;;{% endfor %}
 SET LR10 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
channels:
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR10 1 {% if in0_d3 * ((in0_d2 + 127) // 128) <= 255 %}; INC LR9 {{ in0_d3 * ((in0_d2 + 127) // 128) }}{% endif %} ;;
 {% if in0_d3 * ((in0_d2 + 127) // 128) > 255 %}{{ step('LR9', in0_d3 * ((in0_d2 + 127) // 128)) }}{% endif %}
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR10 {{ cr.clast }} channels ;;
 B next ;;
skip:
 {{ step('LR4', 3 * cin) }}
next:
 INC LR6 1 ;;
 {% if kw > 1 %}SET LR12 CR0 ;; {{ step('LR12', kw) }} BLT.S LR6 LR12 kx ;;{% endif %}
 INC LR5 1 ; BLT.S LR5 {{ cr.khlast }} ky ;;
 INC LR2 1 ;;
 {% if (cout + 127) // 128 > 1 %}
 SET LR12 CR0 ; {{ step('LR12', (cout + 127) // 128) }}
 BLT.S LR2 LR12 full_store ;;
 {% endif %}
 {% if packed %}
 BNE LR14 CR0 packed_store ;;
 BGE.S LR1 {{ cr.xend }} packed_store ;;
 INC LR14 1 ; B advance ;;
packed_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 SET LR14 CR0 ;;
 {% else %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 {% endif %}
 INC LR13 1 ; B advance ;;
 {% if (cout + 127) // 128 > 1 %}
full_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR3 LR4 ; B block ;;
 {% endif %}
advance:
 INC LR1 {{ stride }} ; BLT.S LR1 {{ cr.xend }} ox ;;
 INC LR0 {{ stride }} ; BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
