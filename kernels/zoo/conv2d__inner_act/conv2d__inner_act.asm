{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = 2 if out0_d3 <= 64 else 1 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set wide = pack == 1 and stride == 2 %}
{% set components = 2 if pack == 2 or wide else 1 %}
{% set digits = 2 %}
{% set taps = cin * kh * kw * (2 if wide else 1) %}
{% set tail = taps % 128 %}

{% macro read_line(tag, row, y, slot) %}
 BLT.S {{ y }} CR0 zero_{{ tag }} ;;
 BGE.S {{ y }} {{ cr.in0_d2 }} zero_{{ tag }} ;;
 LD.MULT.CYCLIC {{ row }} {{ cr.in0 }} {{ slot }} ;;
 {% if chunks == 2 %}
 LD.MULT.CYCLIC {{ row }} {{ cr.in0 }} LR14 ; INC {{ row }} 1 ;;
 DEC {{ row }} 1 ;;
 {% endif %}
 {% if in0_d3 % 128 %}
 {% set last_slot = 'LR14' if chunks == 2 else slot %}
 MULT.RC.VE {{ last_slot }} CR1 0 LR10 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.patches }} LR10 ;;
 LD.MULT.CYCLIC LR10 {{ cr.patches }} {{ last_slot }} ;;
 {% endif %}
 B loaded_{{ tag }} ;;
 zero_{{ tag }}:
 LD.MULT.CYCLIC LR10 {{ cr.weights }} {{ slot }} ;;
 {% if chunks == 2 %}LD.MULT.CYCLIC LR10 {{ cr.weights }} LR14 ;;{% endif %}
 loaded_{{ tag }}:
{% endmacro %}

{# Scatter two narrow lines into one contiguous patch. Overlap the last
   group for short tails so no reshape points outside the accumulator. #}
{% macro scatter(slot) %}
 {% set last = [out0_d3 - 8, 0]|max %}
 {% for i in range((last + 7) // 8 + 1) %}
 {% set offset = [8*i, last]|min %}
 {% set step = offset - [8*(i-1), last]|min if i else 0 %}
 MULT.RC.VE {{ slot }} CR1 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD2 LRD0 0{% if step %} ; ADDBI LRD2 {{ step * stride }} ; ADDBI LRD0 {{ step }}{% endif %} ;;
 {% endfor %}
 {% if last %}ADDBI LRD2 {{ -last * stride }} ;;{% endif %}
{% endmacro %}

{# One patch consumed per word. Each digit reuses the same patch panel. #}
{% macro digit(n, tag) %}
 SET LR13 CR0 ; SET LR7 LR10 ; LD.MULT R0 LR8 {{ cr.weights }} ;;
 LD.MULT.CYCLIC LR7 {{ cr.patches }} LR11 ; INC LR8 1 ; DEC LR13 1 ;;
 {% if n > 1 %}
 mac_{{ tag }}:
 MULT.RC.VE LR11 LR13 0 LR14 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR11 {% if pack == 1 %}; BLT.S LR13 {{ 'LR15' if n == 128 else 'LR12' }} mac_{{ tag }}{% endif %} ;;
 {% if pack == 2 %}
 MULT.RC.VE LR11 LR13 0 LR14 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR11 ; BLT.S LR13 {{ 'LR15' if n == 128 else 'LR12' }} mac_{{ tag }} ;;
 {% endif %}
 {% endif %}
 MULT.RC.VE LR11 LR13 0 LR14 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR7 1 {% if pack == 2 %}; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR11{% endif %} ;;
 {% if pack == 2 %}MULT.RC.VE LR11 LR13 0 LR14 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;{% endif %}
{% endmacro %}

 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 {% if wide %}
 SET LR10 CR0 ; SET LR13 CR1 ;;
 INC LR13 255 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR10 ;;
 LD.MULT.CYCLIC LR10 {{ cr.weights }} LR13 ;;
 {% endif %}
 {% if padding %}DEC LR4 {{ padding }} ; DEC LR5 {{ padding * chunks }} ;;{% endif %}
 tile:
 SET LR7 CR1 ; SET LR11 LR5 ;;
 channel_gather:
 SET LR8 LR11 ; SET LR9 LR4 ;;
 vertical:
 SET LR15 CR0 ; SET LR13 CR1 ; SET LR14 CR1 ;;
 INC LR15 128 ; INC LR13 255 ; INC LR14 255 ;;
 INC LR14 128 ; SET LR10 CR0 ;;
 {% if not wide %}
 LD.MULT.CYCLIC LR10 {{ cr.weights }} LR13 ;;
 LD.MULT.CYCLIC LR10 {{ cr.weights }} LR10 ;;
 {% if pack == 1 %}LD.MULT.CYCLIC LR10 {{ cr.weights }} LR14 ;;{% endif %}
 {% endif %}
 {{ read_line('first', 'LR8', 'LR9', 'LR15') }}
 {% if pack == 2 %}
 SET LR13 LR8 ; SET LR12 LR9 ;;
 INC LR13 {{ stride * chunks }} ; INC LR12 {{ stride }} ;;
 {{ read_line('second', 'LR13', 'LR12', 'LR14') }}
 {% endif %}
 SET LR12 CR0 ; SET LR14 CR0 ; SET LR13 LR15 ;;
 INC LR12 {{ kw }} ;;
 {% if components == 2 %}INC LR13 255 ;; INC LR13 1 ;;{% endif %}
 {% if padding %}DEC LR15 {{ padding }} ; DEC LR13 {{ padding }} ;;{% endif %}
 {% if wide %}
 INC LR10 2 ; SET LR0 LR15 ; SET LR1 CR0 ;;
 INC LR0 128 {% if padding %}; INC LR1 {{ padding }}{% endif %} ;;
 {% endif %}
 {% macro horizontal_tap(x=0) %}
 {% if pack == 2 %}
 MULT.RC.VE LR15 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 {{ scatter('LR15') }}
 {% set last = [out0_d3 - 8, 0]|max %}
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR7 ; ADDBI LRD0 {{ out0_d3 - last }} ;;
 MULT.RC.VE LR13 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ;;
 {{ scatter('LR13') }}
 ADDBI LRD0 {{ -out0_d3 - last }} ;;
 {% elif wide %}
 {# Isolate the two input chunks: each patch keeps its own NX8 scale. #}
 MULT.RC.VE LR15 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR14 ;;
 MULT.RC.VE LR0 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR10 ;;
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR7 ;;
 MULT.RC.VE LR0 CR1 0 {{ 'LR1' if x < padding else 'LR14' }} {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR14 ; INC LR7 1 ;;
 MULT.RC.VE LR13 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR10 ; INC LR0 1 {% if x < padding %}; DEC LR1 1{% endif %} ;;
 {% else %}
 MULT.RC.VE LR15 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR7 ; INC LR15 1 ; DEC LR12 1 {% if components == 2 %}; INC LR13 1{% endif %} ;;
 INC LR7 1 {% if not wide %}; BLT.S LR14 LR12 horizontal{% endif %} ;;
 {% endmacro %}
 {% if wide %}
 {% for x in range(kw) %}{{ horizontal_tap(x) }}{% endfor %}
 {% else %}
 horizontal:
 {{ horizontal_tap() }}
 {% endif %}
 INC LR8 {{ chunks }} ; INC LR9 1 ; SET LR12 LR4 ;;
 INC LR12 {{ kh }} ;;
 BLT.S LR9 LR12 vertical ;;
 ADD LR11 LR11 {{ cr.plane }} ; ADD LR12 LR5 {{ cr.input_rows }} ;;
 BLT.S LR11 LR12 channel_gather ;;

 SET LR8 CR1 ; SET LR9 LR6 ; SET LR11 CR0 ;;
 SET LR14 CR0 ; SET LR15 CR0 ; SET LR12 CR0 ;;
 INC LR11 128 ; INC LR15 {{ 126 if pack == 2 else 125 }} ;;
 {% set stop = tail - (2 if pack == 2 else 3) %}
 {% if stop > 0 %}INC LR12 {{ stop }} ;;{% elif stop == -1 %}DEC LR12 1 ;;{% endif %}
 output_channel:
 SET LR7 CR1 ;;
 {% for p in range(digits) %}
 LD.MULT.CYCLIC LR8 {{ cr.weights }} LR11 ;;
 MULT.RC.VE LR11 CR1 0 LR14 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if p == 0 else 'ACC.ADD' }} ; INC LR8 1 ;;
 {% endfor %}
 {% if taps >= 128 %}
 panels:
 SET LR10 LR7 ;;
 {% for p in range(digits) %}{{ digit(128, 'full_' ~ p) }}{% endfor %}
 BLT.S LR7 {{ cr.panels }} panels ;;
 {% endif %}
 {% if tail %}
 SET LR10 LR7 ;;
 {% for p in range(digits) %}{{ digit(tail, 'tail_' ~ p) }}{% endfor %}
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
 ADD LR9 LR9 {{ cr.tiles }} ; BLT.S LR8 {{ cr.weight_rows }} output_channel ;;
 INC LR6 1 ; INC LR4 {{ stride * pack }} ; INC LR5 {{ stride * pack * chunks }} ;;
 BLT.S LR6 {{ cr.tiles }} tile ;;
 HALT ;;
