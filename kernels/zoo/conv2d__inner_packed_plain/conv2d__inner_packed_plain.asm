{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.spatial ~ '.L' %}
{% set ci = cr.in0_d1 %}
{% set w = in0_d3 %}
{% set single = w == 8 or stride == 2 %}
{% set direct = w >= 64 and stride == 1 %}

{# A channel consumes its previous, next, then center row. Replace each
   cyclic slot on its final use, with no staged or requantized inputs. #}
{% macro stream_load(y, edge, step) %}
 {% set ptr,slot = [("LR4","LR0"),("LR6","LR15"),("LR5","LR14")][y] %}
 {% if (y == 0 and edge == 'top') or (y == 1 and edge == 'bottom') %}
 LD.MULT.CYCLIC LR0 {{cr.zero}} {{slot}}
 {% else %}
 LD.MULT.CYCLIC {{ptr}} {{cr.in0}} {{slot}} {% if step %}; ADD {{ptr}} {{ptr}} {{cr.tiles}}{% endif %}
 {% endif %}
{% endmacro %}

{% macro stream_channel(edge, tag, prefetch, repeat, boundary=false, limit='LR9', refill=false) %}
 {% set lo = 3 if w == 128 and edge == 'top' else 0 %}
 {% for i in range(lo,9) if not (w == 128 and edge == 'bottom' and 3 <= i < 6) %}
  {% set prev = 8 if loop.first else (2 if i == 6 and w == 128 and edge == 'bottom' else i-1) %}
  {% set bases = [127-w,127+w,127] %}
  {% set delta = bases[i//3]+i%3-bases[prev//3]-prev%3 %}
  MULT.RC.VE LR7 LR8 0 {{['LR10','LR0','LR11'][i%3]}} {{ds}} {{qi}} ; ACC.ADD
  {% if boundary and loop.last %}
  ; LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; INC LR8 1 ; BLT.S LR13 {{cr.maps}}.L {{tag}}
  {% else %}
  {% if boundary and i == 7 %}; INC LR13 1{% endif %}
  {% if refill and loop.first %}
  {% if w == 128 %}; {{stream_load(2,edge,true)}} {% endif %}; DEC LR8 {{125-i}}
  {% else %}
  {% if prefetch and i%3 == 2 %}; {{stream_load(i//3,edge,true)}}{% endif %}
  ; INC LR8 {{i-prev if not loop.first else i+1}}
  {% endif %}
  {% endif %}
  {% if delta > 0 %}; INC LR7 {{delta}}{% elif delta < 0 %}; DEC LR7 {{delta | abs}}{% endif %}
  {% if loop.last and repeat %}; BLT.S LR8 {{limit}} {{tag}}{% endif %} ;;
 {% endfor %}
{% endmacro %}

{# The panel boundary uses the final MULT's load slot for the next
   weight row. Delay its center-row refill until the next panel starts. #}
{% macro pipelined_panels(edge) %}
 stream_panel_{{edge}}:
 {% if w == 64 %}{{stream_load(2,edge,true)}} ;;{% endif %}
 {{stream_channel(edge,'',true,false,refill=true)}}
 stream_mac_{{edge}}:
 {{stream_channel(edge,'stream_mac_' ~ edge,true,true,limit=cr.panel_bounds ~ '.L')}}
 {{stream_channel(edge,'stream_panel_' ~ edge,true,false,true)}}
{% endmacro %}

{% macro stream_outputs(edge) %}
  {% set full = (in0_d1-1)//14 %}
  {% set tail = in0_d1-full*14 %}
  LD.MULT R0 LR0 {{cr.weights}} ; SET LR3 CR0 ; SET LR12 CR1 ; SUB LR2 LR1 {{cr.tiles}} ;;
  stream_out_{{edge}}:
  SUB LR4 LR1 CR1 ; SUB LR5 LR1 {{cr.tiles}} ; ADD LR6 LR1 CR1 ;;
  MULT.EE LR9 {{'CR1' if bias else 'CR0'}} 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; {{stream_load(1 if w == 128 and edge == 'top' else 0,edge,false)}} ; SET LR7 LR9 ; SET LR8 CR0 ; SET LR13 CR0 ;;
  {% if edge == 'middle' or w == 64 %}{{stream_load(1,edge,false)}} ; INC LR7 2 ; INC LR8 125 ;;
  {% else %}INC LR7 2 ; INC LR8 125 ;;{% endif %}
  {% if full %}
  {{pipelined_panels(edge)}}
  {% endif %}
  {% if w == 64 %}{{stream_load(2,edge,true)}} ;;{% endif %}
  {{stream_channel(edge,'',tail > 1,false,refill=true)}}
  {% if tail > 2 %}
  stream_tail_{{edge}}:
  {{stream_channel(edge,'stream_tail_' ~ edge,true,true,limit=cr.panel_bounds ~ '.H')}}
 {% endif %}
  {% if tail > 1 %}{{stream_channel(edge,'',false,false)}}{% endif %}
  ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR2 LR2 {{cr.tiles}} ; INC LR12 1 ; LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; BLT.S LR12 {{cr.counts}}.L stream_out_{{edge}} ;;
{% endmacro %}

{# Load the previous/current/next packed tiles into slots 0/1/2. #}
{% macro tile_edge(tag, ptr, slot, tile, bound) %}
 {% if tile == 'top' %}BEQ LR1 CR0 zero_{{tag}} ;;
 {% else %}BGE.S LR1 {{bound}} zero_{{tag}} ;;{% endif %}
 LD.MULT.CYCLIC {{ptr}} {{cr.in0}} {{slot}} ; B ready_{{tag}} ;;
 zero_{{tag}}:
 LD.MULT.CYCLIC LR0 {{cr.zero}} {{slot}} ;;
 ready_{{tag}}:
{% endmacro %}

{# Two packed input tiles contribute 32 decimated pixels each. #}
{% macro strided_prepare() %}
 ADD LR4 LR1 LR1 ; SET LR13 CR1 ;;
 SUB LR3 LR4 CR1 ; ADD LR5 LR4 CR1 ; SET LR12 CR0 ;;
 DEC LR12 1 ; SET LR10 CR1 ; SET LR11 CR0 ;;
 DEC LR11 1 ;;
 strided_channel:
 {{tile_edge('stride_prev','LR3','LR15','top',cr.last)}}
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ;;
 LD.MULT.CYCLIC LR5 {{cr.in0}} LR6 ;;
 {% for y in range(-1, 2) %}{% for x in range(-1, 2) %}
  {% set shift = y*w+x %}
  SET LR8 LR0 ; SET LR9 LR6 ;;
  {% if shift >= 0 %}INC LR8 {{shift}} ; INC LR9 {{shift}} ;;
  {% else %}DEC LR8 {{shift | abs}} ; DEC LR9 {{shift | abs}} ;;{% endif %}
  {% set mask = ['LR10','LR0','LR11'][x+1] %}
  MULT.RC.VE LR8 CR1 0 {{mask}} {{cr.spatial}}.H {{qi}} ; ACC.STRIDE {{w}} on on LR0 ;;
  MULT.RC.VE LR9 CR1 0 {{mask}} {{cr.spatial}}.H {{qi}} ; ACC.STRIDE {{w}} on on LR10 ;;
  ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.patches}} LR12 ; INC LR12 1 ;;
 {% endfor %}{% endfor %}
 ADD LR3 LR3 {{cr.maps}} ; ADD LR4 LR4 {{cr.maps}} ; ADD LR5 LR5 {{cr.maps}} ;;
 INC LR13 1 ; BLT.S LR13 {{ci}} strided_channel ;;
{% endmacro %}

{% macro tiny_patch(y,x) %}
 {% set dx = x - 1 %}
 {% if y == 1 and dx == 0 %}
 {# The center tap is already in output lane order. #}
 MULT.RC.VE LR6 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.patches}} LR12 ; INC LR12 1 ;;
 {% else %}
 SET LR9 {{cr.maps}} ; SET LR11 {{cr.maps}} ;;
 ADDBI LRD8 4 ; ADDBI LRD10 4 ;;
 MULT.RC.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR8 {{cr.maps}} ; SET LR10 {{cr.maps}} ;;
 {% for r in range(8) %}
  {% set sy = r + y - 1 %}
  {% set src = 'LR0' if sy < 0 else 'LR7' if sy >= 8 else 'LR6' %}
  {% set sdelta = (sy % 8)*8 - (1 if dx == -1 else 0) if loop.first else ((sy % 8) - ((sy-1) % 8))*8 %}
  {% set ddelta = -(1 if dx == 1 else 0) if loop.first else 8 %}
  MULT.RC.VE {{src}} CR1 0 LR0 {{ds}} {{qi}} ; ACC.RESHAPE LRD8 LRD10 {{1 if dx else 0}}
  {% if sdelta %}; ADDBI LRD8 {{sdelta}}{% endif %}
  {% if ddelta %}; ADDBI LRD10 {{ddelta}}{% endif %} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.patches}} LR12 ; INC LR12 1 ;;
 {% endif %}
{% endmacro %}

{% macro panel(tag) %}
 LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; SET LR4 {{cr.panel_bounds}}.{{'H' if tag == 'tail' else 'L'}} ; SET LR5 LR14 ;;
 mac_{{tag}}:
 {% if single %}
 MULT.RC.VE LR6 LR5 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR12 {{cr.patches}} LR6 ; INC LR12 1 ; INC LR5 1 ; BLT.S LR5 LR4 mac_{{tag}} ;;
 {% else %}
 MULT.RC.VE LR8 LR5 0 LR10 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
 MULT.RC.VE LR6 LR5 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
 MULT.RC.VE LR9 LR5 0 LR11 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR12 {{cr.patches}} LR6 ; INC LR12 1 ; INC LR5 1 ; BLT.S LR5 LR4 mac_{{tag}} ;;
 {% endif %}
{% endmacro %}

 {% if direct %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
 SET LR15 CR0 ; SET LR10 CR1 ; SET LR11 CR0 ;;
  INC LR14 128 ; INC LR15 255 ; DEC LR11 1 ;;
  SET LR9 CR0 ;;
  INC LR15 1 ; INC LR9 127 ;;
 {{stream_outputs('top')}}
 INC LR1 1 ;;
 stream_tile:
 {{stream_outputs('middle')}}
 INC LR1 1 ;;
 BLT.S LR1 {{cr.last}} stream_tile ;;
 {{stream_outputs('bottom')}}
 HALT ;;
 {% else %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR6 CR0 ; SET LR7 CR0 ; DEC LR2 1 ;;
 INC LR6 128 ; INC LR7 128 ;;
 INC LR7 128 ;;
 tile:
 {% if stride == 2 %}
 {# LR15 is reused as the output counter. #}
 SET LR15 LR7 ;; INC LR15 128 ;;
 {{strided_prepare()}}
 {% else %}
 SET LR4 LR1 ; SUB LR3 LR1 CR1 ; ADD LR5 LR1 CR1 ;;
 SET LR12 CR0 ; SET LR13 CR1 ;;
 {% if w == 8 %}DEC LR12 1 ;;{% endif %}
 {% if w != 8 %}
 SET LR8 LR6 ; SET LR9 LR6 ; SET LR10 CR0 ;;
 DEC LR8 {{w}} ; INC LR9 {{w}} ; INC LR10 1 ;;
 SET LR14 {{ci}} ;;
 ADD LR15 LR14 {{ci}} ; DEC LR14 1 ; DEC LR12 1 ;;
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
 {% endif %}

 SET LR3 CR0 ; SET LR15 CR1 ; SET LR14 CR0 ;;
 SUB LR2 LR1 {{cr.tiles}} ; DEC LR3 1 ; DEC LR14 1 ;;
 {% if not single %}
 SET LR8 LR6 ; SET LR9 LR6 ; SET LR11 CR0 ;;
 DEC LR8 1 ; INC LR9 1 ; DEC LR11 1 ;;
 {% endif %}
 output:
 LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; SET LR12 CR0 ;;
 MULT.VE LR0 {{'CR1' if bias else 'CR0'}} 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{cr.patches}} LR6 ;;
 {% set cap = 128 if single else 42 %}
 {% set taps = in0_d1 * (9 if single else 3) %}
 {% if taps // cap <= 8 %}
 {% for p in range(taps // cap) %}{{panel('p' ~ p)}}{% endfor %}
 {% else %}
 SET LR13 CR1 ;;
 panels:
 {{panel('full')}}
 INC LR13 1 ; BLT.S LR13 {{cr.counts}}.H panels ;;
 {% endif %}
 {% if taps % cap %}{{panel('tail')}}{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR2 LR2 {{cr.tiles}} ; INC LR15 1 ; BLT.S LR15 {{cr.counts}}.L output ;;
 INC LR1 1 ; BLT.S LR1 {{cr.last}} tile ;;
 HALT ;;
 {% endif %}
