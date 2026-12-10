{% set f = cr.full ~ '.L' %}
{% macro rows(count, label) %}
 SET LR12 CR0 ;;
 {% for i in range((count + 254) // 255) %} INC LR12 {{ [255, count - i * 255] | min }} ;; {% endfor %}
{{ label }}:
 SET LR9 {{ cr.blocks }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
{{ label }}_block:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
  SET LR3 {{ cr.k }} ;;
  LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
{{ label }}_k:
  LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ; BEQ LR3 CR1 {{ label }}_last ;;
  MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; ADD LR2 LR2 {{ cr.stepk }} ; INC LR11 1 ; B {{ label }}_k ;;
{{ label }}_last:
  MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
 {% if n % 128 %}
 BEQ LR9 CR1 {{ label }}_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 {{ label }}_block ;;
 B {{ label }}_next ;;
 {% if n % 128 %}
{{ label }}_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
 {% endif %}
{{ label }}_next:
  {% if (n + 127) // 128 % 2 %}
  ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
  {% endif %}
  ADD LR7 LR7 {{ cr.outgap }} ; INC LR5 1 ;;
 BLT.S LR5 {{ cr.lanes }} {{ label }}_nowrap ;;
 DEC LR5 128 ; INC LR6 1 ;;
{{ label }}_nowrap:
 DEC LR12 1 ; BNE LR12 CR1 {{ label }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
 SET LR15 CR0 ;; {% for i in range((in0_d0 + 254) // 255) %} INC LR15 {{ [255, in0_d0 - i * 255] | min }} ;; {% endfor %}
batch:
 SET LR6 LR13 ; SET LR5 CR0 ; SET LR7 LR14 ;;
 DEC LR7 1 ;;
 {{ rows(in0_d1, 'full') }}
 {% set bi = in0_d2 * ((in0_d1 + 127) // 128) %}
 {% set ob = ((out0_d2 + 255) // 256) * 2 %}
 {% for i in range((bi + 254) // 255) %} INC LR13 {{ [255, bi - i * 255] | min }} ;; {% endfor %}
 {% for i in range((ob + 254) // 255) %} INC LR14 {{ [255, ob - i * 255] | min }} ;; {% endfor %}
 DEC LR15 1 ; BNE LR15 CR1 batch ;;
 HALT ;;
