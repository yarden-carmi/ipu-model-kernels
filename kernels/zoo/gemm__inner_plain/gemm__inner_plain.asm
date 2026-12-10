{% macro init() %}
 LD.MULT R0 LR13 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro group(count, label, ds) %}
 SET LR10 LR9 ; SET LR7 CR0 ; SET LR14 CR0 ;;
 INC LR7 {{ count }} ;;
 {{ init() }}
{{ label }}_slot:
 SET LR3 LR10 ; SET LR8 {{ cr.batch }} ;;
{{ label }}_batch:
 SET LR2 LR3 ; SET LR1 LR11 ; SET LR4 {{ cr.width }} ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ;;
 {% if k > 128 %}
 DEC LR4 1 ;;
{{ label }}_k:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full }}.L ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ; DEC LR4 1 ; BNE LR4 CR1 {{ label }}_k ;;
 {% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full }}.L ;;
 INC LR14 1 ; ADD LR3 LR3 {{ cr.batch_stride }} ; DEC LR8 1 ;;
 BNE LR14 {{ cr.lanes }} {{ label }}_notfull ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR14 CR0 ;;
 {{ init() }}
{{ label }}_notfull:
 BNE LR8 CR0 {{ label }}_batch ;;
 ADD LR10 LR10 {{ cr.width }} ; DEC LR7 1 ; BNE LR7 CR1 {{ label }}_slot ;;
 {% if (count * in0_d0) % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 {% endif %}
 {% set extra = ((64 * in0_d0 + 127) // 128) - ((count * in0_d0 + 127) // 128) %}
 {% if extra > 0 %}
 SET LR15 CR0 ;;
 {% for x in range((extra + 254) // 255) %} INC LR15 {{ [255, extra - x * 255] | min }} ;; {% endfor %}
{{ label }}_zeros:
 ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR15 1 ; BNE LR15 CR1 {{ label }}_zeros ;;
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
 SET LR13 CR0 ; SET LR6 {{ cr.n }} ;;
 DEC LR5 1 ;;
channel:
 SET LR9 CR0 ;;
 {% if in0_d1 // 64 %}
 SET LR12 {{ cr.groups }} ;;
full_group:
 {{ group(64, 'full', cr.group_ds ~ '.L') }}
 {% for x in range(2) %}{% for y in range(32) %} ADD LR9 LR9 {{ cr.width }} ;; {% endfor %}{% endfor %}
 DEC LR12 1 ; BNE LR12 CR1 full_group ;;
 {% endif %}
 {% if in0_d1 % 64 %}
 {{ group(in0_d1 % 64, 'tail', cr.group_ds ~ '.H') }}
 {% endif %}
 ADD LR11 LR11 {{ cr.width }} ; INC LR13 1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
 HALT ;;
