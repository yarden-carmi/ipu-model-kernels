{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro chunk(width, name) %}
 LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR8 CR0 ;;
 {% if width > 2 %}INC LR8 {{ width - 2 }} ; {% endif %}LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
 {% if width > 1 %}
dot_{{ name }}:
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR1 1 ; BLT.S LR1 LR8 dot_{{ name }} ;;
 {% endif %}
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR11 1 ; INC LR5 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
 SET LR9 LR12 ;;
row:
 SET LR7 CR0 ; SET LR5 CR0 ; SET LR15 LR13 ;;
tile:
 SET LR11 LR2 ; LD.MULT R0 LR7 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR7 1 ;;
 LD.MULT R0 LR7 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR7 1 ;;
 LD.MULT R0 LR7 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
 {% if k // 128 > 0 %}
 SET LR14 CR0 ;;
 {% for i in range((k // 128 + 254) // 255) %}INC LR14 {{ [255, k // 128 - i * 255] | min }} ;; {% endfor %}
chunks:
 {{ chunk(128, 'full') }}
 DEC LR14 1 ;;
 BLT.S CR0 LR14 chunks ;;
 {% endif %}
 {% if k % 128 %}{{ chunk(k % 128, 'tail') }}{% endif %}
 DEC LR15 1 ;;
 BEQ LR15 CR0 last ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
 INC LR10 1 ; INC LR7 1 ; B tile ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
 INC LR10 1 ; ADD LR2 LR2 {{ cr.width }} ; DEC LR9 1 ;;
 BLT.S CR0 LR9 row ;;
 HALT ;;
