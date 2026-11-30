{% set w = in0_d3 %}
{% set p = [in0_d2, [1, 128 // w]|max]|min %}
{% set pack = p if in0_d2 % p == 0 else 1 %}
{% set chunks = (w + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set last_input = cr.clean if w % 128 else cr.in0 %}

{% macro wide_loop(c, name, first, last) %}
 {% set xs = [0, 1, 2] if c == 0 else [2, 1, 0] %}
 {% set final_tap = 3*last + xs[-1] %}
 {% set centre = last_input if c else cr.in0 %}
 setup_{{ c }}_{{ name }}:
 SET LR8 LR15 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} {{ 'LR0' if c == 0 else 'LR4' }} ;;
 {% if c %}INC LR9 1 ;;{% endif %}
 LD.MULT R0 LR8 {{ cr.weights }} ; SET LR7 CR0 ;;
 ADD LR11 LR9 {{ cr.last_channel }} ; {{ 'SUB LR10 LR9 ' ~ cr.full ~ '.H' if first == 0 else 'SET LR10 LR9' }} ;;
 {% if bias %}
 INC LR7 9 ;;
 MULT.EE LR7 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ;;
 SET LR6 LR2 ;; INC LR6 9 ;;
 MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; DEC LR8 1 ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;;
 {% else %}
 MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;;
 {% endif %}
 SET LR7 CR0 ;; INC LR7 {{ 16+final_tap }} ;;
 SET LR6 LR2 ;; INC LR6 {{ 16+final_tap }} ;;
 {% for bank in range(2) %}
 {% set reg = 'LR6' if bank else 'LR7' %}
 wide_channel_{{ c }}_{{ name }}_{{ bank }}:
 {% for y in range(first,last+1) %}
 {% for x in xs %}
 {% set prev = (final_tap if y == first else 3*(y-1)+xs[-1]) if loop.first else 3*y+xs[loop.index0-1] %}
 {% set delta = 3*y+x-prev %}
 MULT.RC.VE LR{{ x+1 }} {{ reg }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;
 {{ 'INC' if delta > 0 else 'DEC' }} {{ reg }} {{ delta|abs }} ;
 {% if loop.first and y == last %}
 ADD LR9 LR9 {{ cr.pitch }} ; INC LR8 2 ; LD.MULT {{ 'R0' if bank else 'R1' }} LR8 {{ cr.weights }} ; BEQ LR9 LR11 wide_edge_{{ c }}_{{ name }}_{{ bank }} ;
 {% elif x == 1 %}
 {{ 'INC' if c == 0 else 'DEC' }} LR10 1 ; LD.MULT.CYCLIC LR10 {{ last_input if c == 0 else cr.in0 }} {{ 'LR4' if c == 0 else 'LR0' }} ;
 {% elif loop.last and y < last %}
 INC LR10 {{ 1 if c == 0 else 3 }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;
 {% elif loop.last %}
 {{ 'SUB LR10 LR9 ' ~ cr.full ~ '.H' if first == 0 else 'SET LR10 LR9' }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;
 {% if bank %}BEQ LR0 CR0 wide_channel_{{ c }}_{{ name }}_0 ;{% endif %}
 {% endif %};;
 {% endfor %}
 {% endfor %}
 {% endfor %}
 {% for bank in range(2) %}
 {% set reg = 'LR6' if bank else 'LR7' %}
 wide_edge_{{ c }}_{{ name }}_{{ bank }}:
 MULT.RC.VE LR2 {{ reg }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; DEC {{ reg }} 1 ; DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR1 {{ reg }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; DEC {{ reg }} 1 ; INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; BEQ LR0 CR0 end_{{ c }} ;;
 {% endfor %}
{% endmacro %}

{# Each channel starts with its centre and high weights already loaded.
   The first high product loads the residuals; the last pair pipelines
   the high weights and centre for the following channel. For two-chunk
   rows, only the tap crossing the chunk seam uses a residual (see fold). #}
{% macro channel_loop(c, name, first, last) %}
 {% if c == 1 %}{{ wide_loop(c, name, first, last) }}{% else %}
 {% set x0 = 0 if c == 0 else 2 %}
 {% set xlast = 2-x0 %}
 {% set final_tap = 3*last + xlast %}
 {% set centre = last_input if c == chunks-1 else cr.in0 %}
 setup_{{ c }}_{{ name }}:
 SET LR8 LR15 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} {{ 'LR0' if c == 0 else 'LR4' }} ;;
 {% if chunks == 1 %}LD.MULT.CYCLIC LR0 {{ cr.weights }} LR4 ;;{% endif %}
 {% if c %}INC LR9 {{ c }} ;{% endif %}
 LD.MULT R0 LR8 {{ cr.weights }} ; SET LR7 CR0 ; SET LR6 LR2 ;;
 ADD LR11 LR9 {{ cr.last_channel }} ; {{ 'SUB LR10 LR9 ' ~ cr.full ~ '.H' if first == 0 else 'SET LR10 LR9' }} ;
 {% if c %}INC LR7 16 ;; INC LR6 16 ;{% endif %}
 {% if bias %}
 INC LR7 9 ;;
 MULT.EE LR7 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR6 9 ; LD.MULT R1 LR8 {{ cr.weights }} ;;
 MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; DEC LR8 1 ; DEC LR7 {{ 9-final_tap }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;;
 DEC LR6 {{ 9-final_tap }} ;;
 {% else %}
 MULT.EE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 {{ final_tap }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;;
 INC LR6 {{ final_tap }} ;;
 {% endif %}
input_channel_{{ c }}_{{ name }}:
 {% for y in range(first, last+1) %}
 {% for x in ([0, 1, 2] if c == 0 else [2, 1, 0]) %}
  {% set single = chunks == 2 and x != xlast %}
 {% set delta = (3*y+x-(final_tap if y == first else 3*(y-1)+xlast)) if loop.first else (1 if c == 0 else -1) %}
 {% set step = ('INC' if delta > 0 else 'DEC') ~ ' ' %}
 MULT.RC.VE LR{{ x+1 }} LR7 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;
 {% if delta %}{{ step }}LR7 {{ delta|abs }} ; {% endif %}
   {% if loop.first and y == first %}
   INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ;
    {% elif loop.last and y == last %}
    ADD LR9 LR9 {{ cr.pitch }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ; BEQ LR9 LR11 final_{{ c }}_{{ name }} ;
    {% elif chunks == 2 and x == 1 %}
    {{ 'INC' if c == 0 else 'DEC' }} LR10 1 ; LD.MULT.CYCLIC LR10 {{ last_input if c == 0 else cr.in0 }} {{ 'LR4' if c == 0 else 'LR0' }} ;
  {% endif %};;
 {% if not single %}
 MULT.RC.VE LR{{ x+1 }} LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;
  {% set rdelta = (3*(first-last) if y == first else 3) if chunks == 2 else delta %}
  {% if rdelta %}{{ 'INC' if rdelta > 0 else 'DEC' }} LR6 {{ rdelta|abs }} ; {% endif %}
    {% if loop.last %}
   {% if y < last %}
   INC LR10 {{ 1 if chunks == 1 or c == 0 else 3 }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ;
   {% else %}
   {{ 'SUB LR10 LR9 ' ~ cr.full ~ '.H' if first == 0 else 'SET LR10 LR9' }} ; LD.MULT.CYCLIC LR10 {{ centre }} LR2 ; BEQ LR0 CR0 input_channel_{{ c }}_{{ name }} ;
  {% endif %}
   {% endif %};;
 {% endif %}
 {% endfor %}
 {% endfor %}
 final_{{ c }}_{{ name }}:
 {% if chunks == 1 %}{{ 'INC' if c == 0 else 'DEC' }} LR6 1 ;{% elif last > first %}INC LR6 3 ;{% endif %} MULT.RC.VE LR{{ xlast+1 }} LR6 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;
 INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if c == chunks-1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; BEQ LR0 CR0 end_{{ c }} ;;
 {% endif %}
{% endmacro %}

{% macro tile(c) %}
 {% if in0_d2 == 1 %}
 {{ channel_loop(c, 'single', 1, 1) }}
 {% else %}
  BEQ LR13 CR0 setup_{{ c }}_top ;;
  BEQ LR13 {{ cr.last_y }} setup_{{ c }}_bottom ;;
 {{ channel_loop(c, 'middle', 0, 2) }}
 {{ channel_loop(c, 'top', 1, 2) }}
 {{ channel_loop(c, 'bottom', 0, 1) }}
 {% endif %}
 end_{{ c }}:
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
 INC LR1 127 ; INC LR2 128 ; INC LR3 129 ;;
 INC LR4 255 ; DEC LR14 1 ;;
 INC LR4 1 ;;
 {% if pack > 1 %}
 SET LR9 CR0 ; SET LR10 CR0 ;;
unpack_row:
 SET LR11 LR2 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR2 ;;
unpack_item:
 MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.clean }} LR10 ;;
 INC LR11 {{ w }} ; INC LR10 1 ;;
 BLT.S LR11 {{ cr.unpack_end }} unpack_item ;;
 INC LR9 1 ;;
 BLT.S LR10 {{ cr.input_rows }} unpack_row ;;
 {% elif w % 128 %}
 SET LR9 CR0 ;;
 {% if chunks > 1 %}INC LR9 {{ chunks-1 }} ;;{% endif %}
clean_tail:
 SET LR10 LR9 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR2 ; INC LR9 {{ chunks }} ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.clean }} LR10 ; BLT.S LR9 {{ cr.input_rows }} clean_tail ;;
 {% endif %}

 SET LR15 CR1 ;;
output_channel:
 SET LR12 CR0 ; SET LR13 CR0 ;;
row:
 {% for c in range(chunks) %}{{ tile(c) }}{% endfor %}
 INC LR12 {{ chunks }} ; INC LR13 1 ;;
 BGE.S {{ cr.last_y }} LR13 row ;;
 SET LR15 LR8 ; BLT.S LR8 {{ cr.weight_rows }} output_channel ;;
 HALT ;;
