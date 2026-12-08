{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 {{ step('LR0', -s0_padding) }}
 {{ step('LR1', -s0_padding * (in0_d3 + 1) * chunks) }}
oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -s0_padding) }}
ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ;;
ky:
 SET LR6 CR0 ; SET LR9 LR14 ; ADD LR7 LR0 LR5 ;;
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.hw }}.H skip_row ;;
kx:
 ADD LR8 LR2 LR6 ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.hw }}.L skip ;;
{% for c in range(chunks) %}
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; SET LR10 CR0 ;;
 INC LR10 {{ [128, in0_d1 - 128*c] | min - 1 }} ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
channels_{{c}}:
 MULT.RC.VE LR15 LR11 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR11 1 ;;
 MULT.RC.VE LR15 LR11 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR11 LR10 channels_{{c}} ;;
{% if not loop.last %} INC LR9 1 ;; {% endif %}
{% endfor %}
next:
 SET LR8 CR0 ; INC LR6 1 ; INC LR9 1 ;;
 INC LR8 {{ s0_kw }} ;;
 BLT.S LR6 LR8 kx ;;
next_row:
 {{ step('LR14', in0_d3 * chunks) }}
 SET LR7 CR0 ; INC LR5 1 ;;
 INC LR7 {{ s0_kh }} ;;
 BLT.S LR5 LR7 ky ;;
 LD.MULT R0 LR13 {{ cr.in1 }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B advance ;;
fullstore:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B block ;;
advance:
 INC LR1 {{ s0_stride * chunks }} ; INC LR2 {{ s0_stride }} ;;
 BLT.S LR2 {{ cr.ends }}.L ox ;;
 ADD LR1 LR1 {{ cr.delta }} ; INC LR0 {{ s0_stride }} ;;
 BLT.S LR0 {{ cr.ends }}.H oy ;;
 HALT ;;
skip:
 ADD LR4 LR4 {{ cr.panel }} {% if chunks > 1 %}; INC LR9 {{ chunks - 1 }}{% endif %} ; B next ;;
skip_row:
 {% for x in range(s0_kw) %} ADD LR4 LR4 {{ cr.panel }} ;; {% endfor %}
 B next_row ;;
