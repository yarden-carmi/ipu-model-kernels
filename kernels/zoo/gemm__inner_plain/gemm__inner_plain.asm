{% set f = cr.full ~ '.L' %}
{% macro dot(prefetch) %}
 MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1{% if prefetch %} ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR12 CR0 ; DEC LR7 1 ;;
row:
 SET LR9 {{ cr.blocks }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
block:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ; SET LR5 CR0 ;;
 {% if k // 128 %}
 SET LR3 {{ cr.chunks }} ;;
 k_chunk:
 SET LR5 {{ cr.minusone }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
 INC LR2 1 ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
 {% for group in range(4) %}
 {% for i in range(32) %}{{ dot(not (group == 3 and i == 31)) }}{% endfor %}
 {% endfor %}
 INC LR11 1 ; DEC LR3 1 ; BNE LR3 CR1 k_chunk ;;
 {% endif %}
 {% if k % 128 %}
 SET LR5 {{ cr.minusone }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
 {% for group in range((k % 128 + 31) // 32) %}
 {% for i in range([32, k % 128 - group * 32] | min) %}
 {{ dot(group * 32 + i + 1 < k % 128) }}
 {% endfor %}
 {% endfor %}
 INC LR11 1 ;;
 {% endif %}
 {% if n % 128 %} BEQ LR9 CR1 tail ;; {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 block ;;
 B next_row ;;
 {% if n % 128 %}
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
 {% endif %}
next_row:
 ADD LR6 LR6 {{ cr.width }} ; INC LR12 1 ;;
 BLT.S LR12 {{ cr.rows }} row ;;
 HALT ;;
