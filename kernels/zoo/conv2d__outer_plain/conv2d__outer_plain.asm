{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for tile in range(0,n|abs,8160) %}{% for k in range(tile,[tile+8160,n|abs]|min,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}{% endfor %}
{% endmacro %}
{% macro dot(bump=false, branch=false) %}
 MULT.RC.VV {{ 'LR12' if compact else 'LR15' }} R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.weights }} {% if bump %}; INC LR11 1{% endif %}{% if branch %}; BLT.S LR11 LR10 dots{% endif %} ;;
{% endmacro %}
{% set width = [cout,128]|min %}
{% set interior = compact and width == 32 and kh == 3 and kw == 3 and stride == 1 and padding == 1 %}
{% macro interior_tap(x) %}
 LD.MULT.CYCLIC LR9 {{ cr.row_delta }} LR15 ; SET LR11 {{ cr.full }}.H ;;
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR8 ;;
 LD.MULT R0 LR4 {{ cr.weights }} {% if x < 2 %}; INC LR9 1 {% endif %} ;;
 {% for c in range(32) %}{{ dot(true) }}{% endfor %}
{% endmacro %}
{% set unroll = 8 if compact else (32 if width % 32 == 0 else (8 if width % 8 == 0 else (4 if width % 4 == 0 else 1))) %}
{% if compact %}
 INC LR12 64 ; INC LR14 128 ;;
 {{ step('LR4', 3 + kh * kw * width) }}
 LD.MULT R0 LR4 {{ cr.weights }} ;;
 SET LR6 {{ cr.input_hw }}.H ; SET LR7 {{ cr.input_hw }}.L ;;
 DEC LR6 1 ; DEC LR7 1 ;;
stage:
 LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR14 ;;
 MULT.RC.VE LR12 LR15 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.row_delta }} LR13 ;;
 INC LR13 1 ; INC LR1 1 ; BLT.S LR1 LR6 stage ;;
 SET LR1 CR0 ; INC LR2 1 ; BLT.S LR2 LR7 stage ;;
 SET LR13 CR0 ;;
{% endif %}
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (in0_d3 + 1) * chunks) }}
oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
ox:
 {% if interior %}
 BLT.S LR0 CR0 edge ;;
 ADD LR7 LR0 CR1 ;;
 BGE.S LR7 {{ cr.yend }} edge ;;
 BLT.S LR2 CR0 edge ;;
 ADD LR7 LR2 CR1 ;;
 BGE.S LR7 {{ cr.xend }} edge ;;
 SET LR4 CR0 ; SET LR14 LR1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; SET LR9 LR14 ; ADD LR8 LR12 LR12 ;;
 {% for y in range(3) %}
 {% if y > 0 %}ADD LR14 LR14 {{ cr.input_hw }}.H ;; SET LR9 LR14 ;;{% endif %}
 {% for x in range(3) %}{{ interior_tap(x) }}{% endfor %}
 {% endfor %}
 B tailstore ;;
 edge:
 {% endif %}
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 SET LR10 {{ cr.panel_tail }}.H ;;
 {% if compact %}DEC LR10 1 ;;{% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
ky:
 SET LR6 CR0 ; SET LR9 LR14 {% if padding %}; ADD LR7 LR0 LR5{% endif %} ;;
 {% if padding %}BLT.S LR7 CR0 skip_row ;;
 BGE.S LR7 {{ cr.input_hw }}.L skip_row ;;
 {% endif %}
kx:
 {% if padding %}ADD LR8 LR2 LR6 {% if chunks > 1 %}; SET LR7 CR0{% endif %} ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.input_hw }}.H skip ;;
 {% endif %}
 {% if compact %}
 SET LR11 {{ cr.full }}.H ; LD.MULT.CYCLIC LR9 {{ cr.row_delta }} LR15 ; SET LR8 CR0 ;;
 INC LR8 128 ;;
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR8 ;;
 {% else %}
 {% if chunks > 1 %}
 {% if not padding %}SET LR7 CR0 ;;{% endif %}
 INC LR7 {{ chunks }} ;;
chunk:
 {% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR15 ; SET LR11 {{ cr.full }}.H ;;
 {% endif %}
 LD.MULT R0 LR4 {{ cr.weights }} ;;
dots:
{% for i in range(unroll) %}
 {{ dot(true, compact and loop.last) }}
 {% if not compact %}{{ dot(false, width > unroll and loop.last) }}{% endif %}
 {% endfor %}
 {% if chunks > 1 %}DEC LR7 1 ; INC LR9 1 ; BNE LR7 CR1 chunk ;;{% endif %}
 {% if padding and kw > 1 %}next:{% endif %}
 {% if kw > 1 %}INC LR6 1 {% if chunks == 1 %}; INC LR9 1{% endif %} ; BLT.S LR6 {{ cr.kernel_last }}.L kx ;;{% endif %}
 {% if padding %}next_row:{% endif %}
 {% if kh > 1 %}
 {% if chunks == 1 %}INC LR5 1 ; ADD LR14 LR14 {{ cr.input_hw }}.H ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% else %}{{ step('LR14', in0_d3 * chunks) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.kernel_last }}.H ky ;;
 {% endif %}{% endif %}
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 {% if interior %}tailstore:{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B advance ;;
fullstore:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; B block ;;
advance:
 {% if stride * chunks > 255 %}{{ step('LR1', stride * chunks - 255) }}{% endif %}
 INC LR1 {{ [stride * chunks, 255] | min }} ; INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.xend }} ox ;;
 {% if compact %}{{ step('LR1', stride * (in0_d3 - out0_d3) * chunks) }}{% endif %}
 {% if not compact %}ADD LR1 LR1 {{ cr.row_delta }} ;{% endif %} INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
 {% if padding %}
skip:
 ADD LR4 LR4 {{ cr.panel_tail }}.L {% if chunks > 1 %}; INC LR9 {{ chunks }}{% endif %} ; B {{ 'next' if kw > 1 else 'next_row' }} ;;
skip_row:
 {% for x in range(kw) %}ADD LR4 LR4 {{ cr.panel_tail }}.L ;;{% endfor %}
 B next_row ;;
 {% endif %}
