{% set chunks = (in0_d1 + 127) // 128 %}
{% set blocks = (out0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}
{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
 {{ step('LR0', -s0_padding) }}
oy:
 SET LR1 CR0 ;;
 {{ step('LR1', -s0_padding) }}
ox:
 SET LR2 CR0 ; SET LR3 CR0 ;;
block:
 SET LR4 LR3 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; SET LR5 CR0 ;;
ky:
 ADD LR7 LR0 LR5 ; SET LR6 CR0 ;;
kx:
 ADD LR8 LR1 LR6 ;;
 BLT.S LR7 CR0 skip ;;
 BGE.S LR7 {{ cr.hw }}.L skip ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.hw }}.H skip ;;
 SET LR9 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
address_y:
 BGE.S LR12 LR7 address_x ;;
 {{ step('LR9', in0_d3 * chunks) }}
 INC LR12 1 ; B address_y ;;
address_x:
 {% for i in range(chunks) %}ADD LR9 LR9 LR8 ;;{% endfor %}
 SET LR10 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
channels:
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR10 1 ; INC LR11 1 {% if chunks == 1 %}; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15{% endif %} ;;
 {% if chunks > 1 %}
 SET LR12 CR0 ;; INC LR12 128 ;;
 BLT.S LR11 LR12 channel_next ;;
 SET LR11 CR0 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
channel_next:
 {% endif %}
 {% if chunks > 1 %}LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;{% endif %} BLT.S LR10 {{ cr.clast }} channels ;;
 B next ;;
skip:
 {{ step('LR4', 3 * s0_cin) }}
next:
 INC LR6 1 ;;
 {% if s0_kw > 1 %}SET LR12 CR0 ;; {{ step('LR12', s0_kw) }} BLT.S LR6 LR12 kx ;;{% endif %}
 INC LR5 1 ;;
 SET LR12 CR0 ;; {{ step('LR12', s0_kh) }}
 BLT.S LR5 LR12 ky ;;
 LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
 INC LR2 1 ;;
 {% if blocks > 1 %}
 SET LR12 CR0 ;; {{ step('LR12', blocks) }}
 BLT.S LR2 LR12 full_store ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B advance ;;
 {% if blocks > 1 %}
full_store:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR3 LR4 ; B block ;;
 {% endif %}
advance:
 INC LR1 {{ s0_stride }} ;;
 SET LR12 CR0 ;; {{ step('LR12', out0_d3 * s0_stride - s0_padding) }}
 BLT.S LR1 LR12 ox ;;
 INC LR0 {{ s0_stride }} ;;
 SET LR12 CR0 ;; {{ step('LR12', out0_d2 * s0_stride - s0_padding) }}
 BLT.S LR0 LR12 oy ;;
 HALT ;;
