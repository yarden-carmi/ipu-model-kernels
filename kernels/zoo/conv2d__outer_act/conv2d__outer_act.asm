{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}

{# Apply both coefficient components before advancing the cyclic window. #}
{% macro column(row, k) %}
 ADD LR15 {{ row }} {{ row }} ; SET LR11 CR0 ; SET LR12 LR2 ;;
 LD.MULT.CYCLIC LR15 {{ cr.compact }} LR1 ;;
 LD.MULT.CYCLIC LR15 {{ cr.compact }} LR2 ; INC LR15 1 ;;
 {% for dy in range(3) %}
 {% set mask = 'LR13' if dy == 0 else 'LR0' %}
 MULT.RC.VE LR12 LR11 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; {% if dy == 0 %}INC LR11 {{ 3*k }} ; DEC LR12 1{% else %}SET LR12 {{ 'LR1' if dy == 1 else 'LR2' }} ; INC LR11 1{% endif %} ;;
 MULT.RC.VE LR12 LR14 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; ADD LR14 LR11 LR1 ;;
 {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 INC LR1 128 ; INC LR2 255 ; SET LR13 CR1 ;;
 INC LR2 1 ; SET LR4 CR0 ; SET LR8 CR0 ;;
 SET LR10 CR0 ;;
 DEC LR10 1 ;;
 channel:
 LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ;;
 LD.MULT R1 LR10 {{ cr.weights }} ; INC LR10 1 ;;
 ADD LR5 LR4 {{ cr.w }} ; SET LR9 LR8 ; SET LR6 LR4 ;;
 SET LR7 LR4 ; ADD LR15 LR4 LR4 ;;
 stage:
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.compact }} LR15 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on_inv off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.compact }} LR15 ; INC LR15 1 ; INC LR7 1 ;;
 INC LR15 1 ; BLT.S LR7 LR5 stage ;;
 pixel:
 ADD LR7 LR4 CR1 ;;
 MULT.EE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR14 LR0 {{ cr.bias_lane }} ;;
 MULT.EE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR14 128 ;;
 BEQ LR4 LR6 no_left ;;
 SET LR3 LR4 ;;
 DEC LR3 1 ;;
 {{ column('LR3', 0) }}
 no_left:
 {{ column('LR4', 1) }}
 BGE.S LR7 LR5 no_right ;;
 {{ column('LR7', 2) }}
 no_right:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR9 ; INC LR4 2 ;;
 ADD LR9 LR9 {{ cr.cout }} ; BLT.S LR4 LR5 pixel ;;
 SET LR4 LR5 ; INC LR8 1 ;;
 BLT.S LR8 {{ cr.cout }} channel ;;
 HALT ;;
