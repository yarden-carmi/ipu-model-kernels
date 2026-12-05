{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.spatial ~ '.L' %}
{% set ci = cr.in0_d1 %}
{% set w = in0_d3 %}

{# Load the previous/current/next packed tiles into slots 0/1/2. #}
{% macro tile_edge(tag, ptr, slot, tile, bound) %}
 {% if tile == 'top' %}BEQ LR1 CR0 zero_{{tag}} ;;
 {% else %}BGE.S LR1 {{bound}} zero_{{tag}} ;;{% endif %}
 LD.MULT.CYCLIC {{ptr}} {{cr.in0}} {{slot}} ; B ready_{{tag}} ;;
 zero_{{tag}}:
 LD.MULT.CYCLIC LR0 {{cr.zero}} {{slot}} ;;
 ready_{{tag}}:
{% endmacro %}

{% macro tiny_patch(y,x) %}
 {% set dx = x - 1 %}
 SET LR11 {{cr.maps}} ;;
 ADDBI LRD10 4 ;;
 SET LR10 {{cr.maps}} ;;
 {% if dx == 1 %}ADDBI LRD10 -1 ;;{% endif %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
 {% for r in range(8) %}
  {% set sy = r + y - 1 %}
  {% set src = 'LR0' if sy < 0 else 'LR7' if sy >= 8 else 'LR6' %}
  SET LR9 {{cr.maps}} {% if not loop.first %}; ADDBI LRD10 8{% endif %} ;;
  ADDBI LRD8 4 ;;
  SET LR8 {{cr.maps}} ;;
  {% if sy % 8 %}ADDBI LRD8 {{(sy % 8)*8}} ;;{% endif %}
  {% if dx == -1 %}ADDBI LRD8 -1 ;;{% endif %}
  MULT.RC.VE {{src}} CR1 0 LR0 {{ds}} {{qi}} ; ACC.RESHAPE LRD8 LRD10 {{1 if dx else 0}} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.patches}} LR12 ; INC LR12 1 ;;
{% endmacro %}

{% macro panel(n, tag) %}
 LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; SET LR4 {{cr.panel_bounds}}.{{'H' if tag == 'tail' else 'L'}} ; SET LR5 LR14 ;;
 mac_{{tag}}:
 {% if w == 8 %}
 MULT.RC.VE LR6 LR5 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR12 {{cr.patches}} LR6 ; INC LR12 1 ; INC LR5 1 ; BLT.S LR5 LR4 mac_{{tag}} ;;
 {% else %}
 MULT.RC.VE LR8 LR5 0 LR10 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
 MULT.RC.VE LR6 LR5 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
 MULT.RC.VE LR9 LR5 0 LR11 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR12 {{cr.patches}} LR6 ; INC LR12 1 ; INC LR5 1 ; BLT.S LR5 LR4 mac_{{tag}} ;;
 {% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR6 CR0 ; SET LR7 CR0 ; DEC LR2 1 ;;
 INC LR6 128 ; INC LR7 128 ;;
 INC LR7 128 ;;
 tile:
 SET LR4 LR1 ; SUB LR3 LR1 CR1 ; ADD LR5 LR1 CR1 ;;
 SET LR12 CR0 ; SET LR13 CR1 ;;
 DEC LR12 1 ;;
 {% if w != 8 %}
 SET LR8 LR6 ; SET LR9 LR6 ; SET LR10 CR0 ;;
 DEC LR8 {{w}} ; INC LR9 {{w}} ; INC LR10 1 ;;
 SET LR14 {{ci}} ;;
 ADD LR15 LR14 {{ci}} ; DEC LR14 1 ;;
 DEC LR15 1 ;;
 {% endif %}
 prepare:
 {{tile_edge('prev','LR3','LR0','top',cr.last)}}
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR6 ;;
 {{tile_edge('next','LR5','LR7','bottom',cr.last)}}
 {% if w == 8 %}
 {% for y in range(3) %}{% for x in range(3) %}{{tiny_patch(y,x)}}{% endfor %}{% endfor %}
 {% else %}
 {% for slot,ptr in [('LR8','LR12'),('LR6','LR14'),('LR9','LR15')] %}
 MULT.RC.VE {{slot}} CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.patches}} {{ptr}} ; INC {{ptr}} 1 ;;
 {% endfor %}
 {% endif %}
 ADD LR3 LR3 {{cr.tiles}} ; ADD LR4 LR4 {{cr.tiles}} ; ADD LR5 LR5 {{cr.tiles}} ;;
 INC LR13 1 ; BLT.S LR13 {{ci}} prepare ;;

 SET LR3 CR0 ; SET LR15 CR1 ; SET LR14 CR0 ;;
 SUB LR2 LR1 {{cr.tiles}} ;;
 DEC LR3 1 ; DEC LR14 1 ;;
 {% if w != 8 %}
 SET LR8 LR6 ; SET LR9 LR6 ; SET LR11 CR0 ;;
 DEC LR8 1 ; INC LR9 1 ; DEC LR11 1 ;;
 {% endif %}
 output:
 LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; SET LR12 CR0 ;;
 MULT.VE LR0 {{'CR1' if bias else 'CR0'}} 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{cr.patches}} LR6 ;;
 {% set cap = 128 if w == 8 else 42 %}
 {% set taps = in0_d1 * (9 if w == 8 else 3) %}
 {% if taps // cap <= 8 %}
 {% for p in range(taps // cap) %}{{panel(cap if w == 8 else cap*3, 'p' ~ p)}}{% endfor %}
 {% else %}
 SET LR13 CR1 ;;
 panels:
 {{panel(cap if w == 8 else cap*3, 'full')}}
 INC LR13 1 ; BLT.S LR13 {{cr.counts}}.H panels ;;
 {% endif %}
 {% if taps % cap %}{{panel((taps % cap) * (1 if w == 8 else 3), 'tail')}}{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR2 LR2 {{cr.tiles}} ; INC LR15 1 ; BLT.S LR15 {{cr.counts}}.L output ;;
 INC LR1 1 ; BLT.S LR1 {{cr.last}} tile ;;
 HALT ;;
