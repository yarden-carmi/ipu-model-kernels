{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}

{# LR1 is the flat window origin. LR15 selects cyclic slot zero. #}
 INC LR12 128 ;;
 {{ step('LR0', -padding) }}
 {{ step('LR1', -padding * (w + 1)) }}
oy:
 SET LR2 CR0 ;;
 {{ step('LR2', -padding) }}
ox:
 SET LR3 CR0 ; SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR14 LR1 ; INC LR4 1 ;;
ky:
 SET LR6 CR0 ;;
kx:
 ADD LR7 LR0 LR5 ; ADD LR8 LR2 LR6 ;;
 BLT.S LR7 CR0 skip ;;
 BGE.S LR7 {{ cr.h }} skip ;;
 BLT.S LR8 CR0 skip ;;
 BGE.S LR8 {{ cr.w }} skip ;;
 ADD LR9 LR14 LR6 ; SET LR10 {{ cr.panel }} ;;
{% if chunks > 1 %}
 SET LR7 LR9 ;;
{% for i in range(chunks - 1) %}
 ADD LR9 LR9 LR7 ;;
{% endfor %}
{% endif %}
{% if guard %}
 {# Keep one weight ahead across channel groups and input chunks. The folded
    guard row makes the final lookahead valid even at the end of the tensor. #}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; SET LR7 CR0 ;;
 {# The fused branch tests the old scalar index (126 on the last word). #}
 INC LR7 126 ;;
chunk:
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 CR0 ;;
 DEC LR11 1 ; DEC LR10 128 ; INC LR9 1 ;;
channels:
{% for i in range(32) %}
 {% set current = 'LR15' if i % 2 == 0 else 'LR12' %}
 {% set following = 'LR12' if i % 2 == 0 else 'LR15' %}
 LD.MULT.CYCLIC LR4 {{ cr.weights }} {{ following }} ; MULT.RC.VE {{ current }} LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 {% if i == 31 %}; BLT.S LR11 LR7 channels{% endif %} ;;
{% endfor %}
 BLT.S CR0 LR10 chunk ;;
 BEQ LR15 CR0 next ;;
{% else %}
chunk:
 LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 CR0 ;;
 INC LR9 1 ;;
channels:
 LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; DEC LR10 16 ;;
{% for i in range(16) %}
 {% set current = 'LR15' if i % 2 == 0 else 'LR12' %}
 {% set following = 'LR12' if i % 2 == 0 else 'LR15' %}
 {% if i < 15 %} LD.MULT.CYCLIC LR4 {{ cr.weights }} {{ following }} ; {% endif %} MULT.RC.VE {{ current }} LR11 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 {% if i > 0 %}; INC LR11 1{% endif %} ;;
{% endfor %}
 INC LR11 1 ; BEQ LR10 CR0 next ;;
 BLT.S LR11 LR12 channels ;;
 BEQ LR15 CR0 chunk ;;
{% endif %}
skip:
 ADD LR4 LR4 {{ cr.panel }} ;;
next:
 INC LR6 1 ; SET LR7 CR0 ;;
 INC LR7 {{ kw }} ;;
 BLT.S LR6 LR7 kx ;;
 INC LR5 1 ; SET LR7 CR0 ;;
 ADD LR14 LR14 {{ cr.w }} ;;
 INC LR7 {{ kh }} ;;
 BLT.S LR5 LR7 ky ;;
 INC LR3 1 {% if guard %}; INC LR4 1{% endif %} ;;
 BLT.S LR3 {{ cr.blocks }} fullstore ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; BEQ LR15 CR0 advance ;;
fullstore:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; BEQ LR15 CR0 block ;;
advance:
 INC LR1 {{ stride }} ; INC LR2 {{ stride }} ;;
 BLT.S LR2 {{ cr.xend }} ox ;;
 ADD LR1 LR1 {{ cr.row_delta }} ;
 INC LR0 {{ stride }} ;;
 BLT.S LR0 {{ cr.yend }} oy ;;
 HALT ;;
