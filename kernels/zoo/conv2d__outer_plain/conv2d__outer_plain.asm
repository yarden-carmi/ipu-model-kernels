{# The original channel stream holds the pixel chunk in R0 and looks ahead
   one weight row. Spatial strides follow the handed x-major input. #}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro channel(high, back=false) %}
 MULT.RC.VE LR15 LR11 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 {% if high %}; INC LR11 1{% endif %}{% if back %}; BLT.S LR11 LR10 channels{% endif %} ;;
{% endmacro %}
{% macro store(mask) %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
{% endmacro %}
{% for p in range(padding) %}
 DEC LR0 1 ; SUB LR12 LR12 {{ cr.row_delta }}.L ;;
 DEC LR12 {{ chunks }} ;;
{% endfor %}
oy:
 SET LR2 CR0 ; SET LR1 LR12 ;;
{% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ;;
ky:
 SET LR6 CR0 ; SET LR9 LR14 {% if padding %}; ADD LR7 LR0 LR5{% endif %} ;;
{% if padding %}
 BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
{% endif %}
kx:
{% if padding %}
 ADD LR8 LR2 LR6 ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
{% endif %}
{% if chunks > 1 %}
 SET LR7 CR0 ; SET LR8 LR9 ;;
 INC LR7 {{ chunks }} ;;
chunk:
{% endif %}
 LD.MULT R0 {{ 'LR8' if chunks > 1 else 'LR9' }} {{ cr.in0 }} ; SET LR11 {{ cr.full }}.H ; SET LR10 {{ cr.panel_tail }}.H ;;
{% if chunks > 1 and cin % 128 %}
 BEQ LR7 CR1 chunk_tail ;;
 SET LR10 CR0 ;;
 INC LR10 128 ;;
chunk_tail:
{% endif %}
 DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
channels:
 {{ channel(true) }}
 {{ channel(false, true) }}
{% if chunks > 1 %}
 DEC LR7 1 ; INC LR8 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
{% if cin % 16 %}INC LR4 {{ 2 * (16 - cin % 16) }} ;;{% endif %}
{% if kw > 1 %}
next:
 INC LR6 1 ; ADD LR9 LR9 {{ cr.row_delta }}.L ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;
{% endif %}
next_row:
{% if kh > 1 %}
 INC LR5 1 ; INC LR14 {{ chunks }} ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
{% endif %}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 {{ store(cr.tail ~ '.L') }}
 INC LR13 1 ; INC LR2 {{ stride }} ;;
 BGE.S LR2 {{ cr.xend }} next_output_row ;;
{% for s in range(stride) %}ADD LR1 LR1 {{ cr.row_delta }}.L ;;{% endfor %}
 B ox ;;
next_output_row:
 ADD LR12 LR12 {{ cr.row_delta }}.H ; INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
fullstore:
 {{ store(full) }}
 INC LR13 1 ; B block ;;
{% if padding %}
skip:
 ADD LR4 LR4 {{ cr.panel_tail }}.L ; B {{ 'next' if kw > 1 else 'next_row' }} ;;
skip_row:
{% for x in range(kw) %}ADD LR4 LR4 {{ cr.panel_tail }}.L ;;{% endfor %}
 B next_row ;;
{% endif %}
