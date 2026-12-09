{% set f = cr.full ~ '.L' %}
{% macro rows(count, label) %}
 SET LR12 CR0 ;; INC LR12 {{ count }} ;;
{{ label }}:
 SET LR9 {{ cr.blocks }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
{{ label }}_block:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
 SET LR3 {{ cr.k }} ;;
{{ label }}_k:
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.stepk }} ; INC LR11 1 ; DEC LR3 1 ; BNE LR3 CR1 {{ label }}_k ;;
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
 {% if in0_d0 // 128 %} INC LR6 {{ in0_d0 // 128 }} ;; {% endif %}
 {% if in0_d0 % 128 %}
 INC LR5 {{ in0_d0 % 128 }} ;;
 BLT.S LR5 {{ cr.lanes }} {{ label }}_nowrap ;;
 DEC LR5 128 ; INC LR6 1 ;;
{{ label }}_nowrap:
 {% endif %}
 DEC LR12 1 ; BNE LR12 CR1 {{ label }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
 DEC LR7 1 ; SET LR14 CR0 ;;
 SET LR15 CR0 ;; {% for i in range((in0_d0 + 254) // 255) %} INC LR15 {{ [255, in0_d0 - i * 255] | min }} ;; {% endfor %}
batch:
 SET LR8 LR13 ; SET LR4 CR0 ;;
 {% for i in range(((in0_d1 // 64) + 254) // 255) %} INC LR4 {{ [255, (in0_d1 // 64) - i * 255] | min }} ;; {% endfor %}
 {% if in0_d1 >= 64 %}
group:
 SET LR6 LR8 ; SET LR5 LR14 ;;
 {{ rows(64, 'full') }}
 ADD LR8 LR8 {{ cr.runrows }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
 {% endif %}
 {% if in0_d1 % 64 %}
 SET LR6 LR8 ; SET LR5 LR14 ;;
 {{ rows(in0_d1 % 64, 'partial') }}
 {% endif %}
 INC LR14 1 ; BLT.S LR14 {{ cr.lanes }} batch_nowrap ;;
 SET LR14 CR0 ; INC LR13 1 ;;
batch_nowrap:
 DEC LR15 1 ; BNE LR15 CR1 batch ;;
 HALT ;;
