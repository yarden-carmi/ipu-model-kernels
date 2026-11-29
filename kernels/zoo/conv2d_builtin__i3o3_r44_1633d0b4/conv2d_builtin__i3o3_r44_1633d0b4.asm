{% set chunks = (in0_d3 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set last_input = cr.clean if in0_d3 % 128 else cr.in0 %}

{# The first product loads the residual weights; the second loads the
   neighbouring chunk. Each final residual preloads the next centre. #}
{% macro tile(c, mode, ys) %}
 {% set tag = mode ~ '_' ~ c %}
 {% set direction = 1 if c == 0 else -1 %}
 {% set x0 = 0 if c == 0 else 2 %}
 {% set last_tap = 3*ys[-1] + 2-x0 %}
 {% set centre = last_input if c == chunks-1 else cr.in0 %}
 SET LR8 LR15 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} {{ 'LR0' if c == 0 else 'LR4' }} ;;
 {% if chunks == 1 %}LD.MULT.CYCLIC LR0 {{ cr.weights }} LR4 ;;{% endif %}
 {% if c %}INC LR9 {{ c }} ;;{% endif %}
 LD.MULT R0 LR8 {{ cr.weights }} ; SET LR7 CR0 ;;
 INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ; INC LR7 9 ; SET LR6 LR2 ;;
 DEC LR8 1 ; INC LR6 9 ; MULT.EE LR7 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;;
 MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; {{ 'SUB LR10 LR9 ' ~ cr.full ~ '.H' if ys[0] == 0 else 'SET LR10 LR9' }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;;
  {% if c == 0 %}DEC LR7 {{ 9-last_tap }} ; DEC LR6 {{ 9-last_tap }} ;;{% else %}INC LR7 {{ 7+last_tap }} ; INC LR6 {{ 7+last_tap }} ;;{% endif %}
 input_channel_{{ tag }}:
 {% for y in ys %}
  {% set first_y = loop.first %}
  {% set last_y = loop.last %}
   {# On the outer rows, only the tap that crosses the chunk boundary uses a residual. #}
  {% set single_middle = chunks == 2 and y != 1 %}
 {% for i in range(3) %}
 {% set x = x0 + i * direction %}
 {% set delta = (3*y+x-last_tap if first_y else 3-2*direction) if i == 0 else direction %}
 {% set op = 'INC' if delta > 0 else 'DEC' %}
 {% if delta %}{{ op }} LR7 {{ delta|abs }} ;{% endif %}
 MULT.RC.VE LR{{ x+1 }} LR7 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;
  {% if first_y and i == 0 %}INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ;{% endif %}
  {% if single_middle and i == 1 %}{{ 'INC' if c == 0 else 'DEC' }} LR10 1 ; LD.MULT.CYCLIC LR10 {{ last_input if c == 0 else cr.in0 }} {{ 'LR4' if c == 0 else 'LR0' }} ;{% endif %}
 {% if last_y and i == 2 %}INC LR8 1 ; ADD LR9 LR9 {{ cr.channel_pitch }} ; LD.MULT R0 LR8 {{ cr.weights }} ; BGE.S LR9 LR11 final_{{ tag }} ;{% endif %} ;;
   {% if not single_middle or i == 2 %}
   {% set rdelta = (3*y+x-last_tap if first_y else 3) if single_middle else delta %}
  {% if rdelta %}{{ 'INC' if rdelta > 0 else 'DEC' }} LR6 {{ rdelta|abs }} ;{% endif %}
 MULT.RC.VE LR{{ x+1 }} LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;
 {% if i == 0 and chunks == 2 %}
 {{ 'INC' if c == 0 else 'DEC' }} LR10 1 ; LD.MULT.CYCLIC LR10 {{ last_input if c == 0 else cr.in0 }} {{ 'LR4' if c == 0 else 'LR0' }} ;
 {% elif i == 2 %}
 {% if last_y %}
 {{ 'SUB LR10 LR9 ' ~ cr.full ~ '.H' if ys[0] == 0 else 'SET LR10 LR9' }} ;
 {% else %}
 INC LR10 {{ chunks - (direction if chunks == 2 else 0) }} ;
 {% endif %}
 LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;
 {% if last_y %}BEQ LR0 CR0 input_channel_{{ tag }} ;{% endif %}
  {% endif %} ;;
  {% endif %}
 {% endfor %}
 {% endfor %}
 final_{{ tag }}:
   {% set d = (3 if ys|length > 1 else 0) if chunks == 2 and ys[-1] != 1 else direction %}
   {% if d %}{{ 'INC' if d > 0 else 'DEC' }} LR6 {{ d|abs }} ;{% endif %} MULT.RC.VE LR{{ 3 if c == 0 else 1 }} LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
 INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if c == chunks-1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR12 CR0 ;;
 SET LR13 CR0 ; SET LR14 CR0 ; INC LR1 127 ;;
 INC LR2 128 ; INC LR3 129 ; INC LR4 255 ;;
 INC LR4 1 ; DEC LR14 1 ;;
 {% if in0_d3 % 128 %}
 {# Zero the physical tail before shifted windows can read it. #}
 SET LR9 {{ 'CR1' if chunks > 1 else 'CR0' }} ;;
 clean_tail:
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR2 ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.clean }} LR9 ;;
 INC LR9 {{ chunks }} ; BLT.S LR9 LR5 clean_tail ;;
 {% endif %}
 row:
 SET LR15 CR1 ; ADD LR11 LR12 {{ cr.next_batch }} ;;
 BEQ LR13 CR0 channel_top ;;
 BEQ LR13 {{ cr.last_y }} channel_bottom ;;
 channel_middle:
 {% for c in range(chunks) %}{{ tile(c, 'middle', [0,1,2]) }}{% endfor %}
 SET LR15 LR8 ; BLT.S LR8 {{ cr.weight_rows }} channel_middle ;;
 BEQ LR0 CR0 row_finish ;;
 channel_top:
 {% for c in range(chunks) %}{{ tile(c, 'top', [1] if in0_d2 == 1 else [1,2]) }}{% endfor %}
 SET LR15 LR8 ; BLT.S LR8 {{ cr.weight_rows }} channel_top ;;
 BEQ LR0 CR0 row_finish ;;
 channel_bottom:
 {% for c in range(chunks) %}{{ tile(c, 'bottom', [0,1]) }}{% endfor %}
 SET LR15 LR8 ; BLT.S LR8 {{ cr.weight_rows }} channel_bottom ;;
 row_finish:
 INC LR12 {{ chunks }} ; INC LR13 1 ;;
 BLT.S {{ cr.last_y }} LR13 next_batch ;;
 BEQ LR0 CR0 row ;;
 next_batch:
 ADD LR12 LR12 {{ cr.next_batch }} ; SET LR13 CR0 ;;
 INC LR14 1 ;;
 BLT.S LR14 {{ cr.out_rows }} more_batches ;;
 HALT ;;
 more_batches:
 DEC LR14 1 ; BEQ LR0 CR0 row ;;
