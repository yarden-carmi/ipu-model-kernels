{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro patch(y) %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR11 LR13 ; SET LR12 CR0 ;;
 INC LR12 {{ y + 1 }} {% if y == 0 %}; DEC LR11 1 {% elif y == 2 %}; INC LR11 1 {% endif %} ;;
 LD.MULT R0 LR12 {{ cr.masks }} ; BLT.S LR9 CR0 skip_{{ y }} ;;
 BGE.S LR9 {{ cr.in0_d3 }} skip_{{ y }} ;;
 LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR13 ;;
 MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
 skip_{{ y }}:
 ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}
{% macro panel(tag, limit) %}
 LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR5 1 ; DEC LR7 1 ;;
 mac_{{ tag }}:
 MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; BLT.S LR7 {{ limit }} mac_{{ tag }} ;;
 MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ;;
 INC LR13 128 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
 tile:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
 SET LR1 CR0 ; SET LR5 LR2 ;;
 DEC LR5 1 ;;
 kx:
 SET LR7 LR5 ; SET LR6 CR0 ;;
 {% if in0_d2 == 128 %}
 BLT.S LR5 CR0 channel ;;
 BGE.S LR5 {{ cr.in0_d3 }} channel ;;
 SET LR9 CR1 ; SET LR10 CR0 ; SET LR11 LR13 ;;
 DEC LR10 1 ; DEC LR11 1 ; SET LR12 LR13 ;;
 INC LR12 1 ; SET LR6 CR1 ; DEC LR1 1 ;;
 fast_channel:
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ;;
 MULT.RC.VE LR11 CR1 0 LR9 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ;;
 MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ;;
 MULT.RC.VE LR12 CR1 0 LR10 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR6 1 ; ADD LR7 LR7 {{ cr.in0_d3 }} ; BLT.S LR6 {{ cr.in0_d1 }} fast_channel ;;
 INC LR1 1 ; B channel_done ;;
 {% endif %}
 channel:
 SET LR9 LR5 ; SET LR10 LR7 ;;
 {% for y in range(3) %}{{ patch(y) }}{% endfor %}
 INC LR6 1 ; ADD LR7 LR7 {{ cr.in0_d3 }} ;;
 BLT.S LR6 {{ cr.in0_d1 }} channel ;;
 {% if in0_d2 == 128 %}channel_done:{% endif %}
 INC LR5 1 ; SET LR8 LR2 ;;
 INC LR8 2 ;;
 BLT.S LR5 LR8 kx ;;
 {% set tail = 9 * in0_d1 % 128 %}
 SET LR5 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 SET LR14 CR0 ; INC LR8 125 ; SET LR10 LR3 ;;
 {% if tail > 3 %}INC LR9 {{ tail - 3 }} ;;{% endif %}
 {% if tail == 2 %}DEC LR9 1 ;;{% endif %}
 {% if panels %}INC LR14 {{ panels }} ;;{% endif %}
 output_channel:
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
 {% if panels %}
 panel:
 {{ panel('full', 'LR8') }}
 INC LR6 1 ;;
 BLT.S LR6 LR14 panel ;;
 {% endif %}
 {% if tail > 1 %}{{ panel('tail', 'LR9') }}{% elif tail == 1 %}
 LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR5 1 ;;
 MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
 ADD LR10 LR10 {{ cr.out0_d3 }} ; BLT.S LR5 {{ cr.weight_rows }} output_channel ;;
 INC LR3 1 ; INC LR2 1 ;;
 BLT.S LR2 {{ cr.out0_d3 }} tile ;;
 HALT ;;
