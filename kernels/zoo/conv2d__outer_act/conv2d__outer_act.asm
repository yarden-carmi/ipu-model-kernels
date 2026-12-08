{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 %}
{% set ntaps = (98 if kh == 7 else (15 if not dense and (pack > 1 or chunks == 2) else 9)) * cin %}
{% set mixed = kh == 3 and stride == 1 and cin > 64 %}
{% set direct = kh == 3 and stride == 1 and chunks == 1 and in0_d2 == out0_d2 and in0_d2 < 128 and in0_d2 > 1 %}

{# Load the three adjacent columns once per input channel. The signed
   lane shift handles the vertical taps without a separate mask load. #}
{% macro direct_gather(tag, prev, next) %}
 direct_{{ tag }}:
 {% if prev %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; ADD LR6 LR6 LR8 ;;{% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11 ; ADD LR4 LR4 LR8 ; SET LR9 LR13 ; DEC LR1 1 ;;
 {% for slot in range(3) %}
 {% for delta in [-1,0,1] %}
 {{ 'MULT.RC.VV LR9 R0' if delta == 1 else 'MULT.RC.VE LR9 CR1' }} 0 {{ 'LR2' if delta == -1 else 'LR0' }} {{ cr.tail }}.L {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR9 {{ 126 if slot and delta == -1 else 1 }}
 {%- if next and slot == 0 and delta == -1 %} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; ADD LR7 LR7 LR8{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR1 1 ; BLT.S LR4 LR14 direct_{{ tag }} ;;
 B gathered ;;
{% endmacro %}

{# The cyclic window is [previous, current, next]. Missing rows are zero. #}
{% macro neighbors(tag) %}
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ; SET LR6 LR9 ; SET LR7 LR9 ; SET LR8 LR5 ;;
 {% if stride == 2 %}ADD LR8 LR8 LR5 ;;{% endif %}
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ; DEC LR6 1 ; INC LR7 1 ;;
 {% if pack == 1 %}
 {% if tag == 'top' %}DEC LR8 {{ chunks }} ;;{% elif tag == 'bottom' %}INC LR8 {{ chunks }} ;;{% endif %}
 {% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; BEQ LR8 CR0 no_prev_{{ tag }} ;;
 LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
 no_prev_{{ tag }}:
 INC LR8 1 ;;
 {% if stride == 2 %}SET LR15 CR0 ;; INC LR15 {{ in0_d3 }} ;;{% endif %}
 BGE.S LR8 {{ 'LR15' if stride == 2 else cr.tiles }} no_next_{{ tag }} ;;
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ;;
 no_next_{{ tag }}:
{% endmacro %}

{% macro sample(delta) %}
 SET LR15 LR11 ; LD.MULT R0 LR10 {{ cr.masks }} ;;
 {% if delta < 0 %}DEC LR15 {{ -delta }} ;;{% elif delta > 0 %}INC LR15 {{ delta }} ;;{% endif %}
  MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.STRIDE 64 on off LR0' if stride == 2 else 'ACC.ADD.FIRST' }} ; ACTIVATE.QUANTIZE identity {{ cr.tail ~ '.L' if stride == 2 else full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR10 1 ;;
 INC LR1 1 ;;
{% endmacro %}

{% macro patches(ky) %}
 {% if pack == 1 %}
 SET LR9 LR4 ; SET LR8 LR5 ;;
 {% if stride == 2 %}ADD LR8 LR8 LR5 ;;{% endif %}
 {% if ky == -1 %}DEC LR9 {{ chunks }} ; DEC LR8 {{ chunks }} ;;{% elif ky == 1 %}INC LR9 {{ chunks }} ; INC LR8 {{ chunks }} ;;{% endif %}
 BLT.S LR8 CR0 zero_{{ ky+1 }} ;;
  {% if stride == 2 %}SET LR15 CR0 ;; INC LR15 {{ in0_d3 }} ;;{% endif %}
  BGE.S LR8 {{ 'LR15' if stride == 2 else cr.tiles }} zero_{{ ky+1 }} ;;
 {{ neighbors(['top','middle','bottom'][ky+1]) }}
 B patch_{{ ky+1 }} ;;
 zero_{{ ky+1 }}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR11 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ;;
 patch_{{ ky+1 }}:
 {% endif %}
 {% for kx in [-1,0,1] %}
 {% set delta = kx + (ky * in0_d3 if pack > 1 else 0) %}
 {{ sample(delta) }}
 {% if not dense and ((pack > 1 and ky != 0) or (chunks == 2 and kx != 0)) %}
 {{ sample(delta + (ky * (128 - pack * in0_d3) if pack > 1 else 0)) }}
 {% endif %}
 {% endfor %}
{% endmacro %}

{# For dense tiles with hardware-sized partitions, cut horizontal edges in
   MULT and load zero vertical neighbors once per boundary tile. The row,
   window, and patch cursors are advanced before their operands are read. #}
{% macro dense_gather(tag, prev, next) %}
 gather_{{ tag }}:
 {% if prev %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; ADD LR6 LR6 {{ cr.tiles }} ;;{% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11 ; SET LR9 LR10 ; ADD LR4 LR4 {{ cr.tiles }} ;;
 {% for ky in range(3) %}
 {% for kx in range(3) %}
 MULT.RC.VE LR9 CR1 0 {{ ['LR13', 'LR0', 'LR15'][kx] }} {{ cr.tail }}.L {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR9 {{ in0_d3 - 2 if ky and kx == 0 else 1 }}
 {%- if next and ky == 0 and kx == 0 %} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; ADD LR7 LR7 {{ cr.tiles }}{% endif %}
 {%- if ky == 2 and kx == 2 %} ; BLT.S LR4 LR14 gather_{{ tag }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 B gathered ;;
{% endmacro %}

{# Each panel is stored as two or three components. Rewind the patch
   pointer between components, never rounding the accumulated output. #}
{% macro panel(n, tag, short=false) %}
 {% if not dense %}SET LR10 LR4 ; SET LR14 CR0 ;;
 {% if short %}DEC LR14 1 ;;{% endif %}
 part_{{ tag }}:
 SET LR4 LR10 ; SET LR7 CR0 ;;
 {% else %}SET LR7 CR0 ;;{% endif %}
 LD.MULT R0 LR5 {{ cr.weights }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 ; INC LR5 1 ; DEC LR7 1 ;;
 {% if n > 1 %}
 mac_{{ tag }}:
 MULT.RC.VE LR11 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 ; BLT.S LR7 {{ 'LR8' if n == 128 else 'LR9' }} mac_{{ tag }} ;;
 {% endif %}
 MULT.RC.VE LR11 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
 {% if not dense %}INC LR14 1 ;;
 BLT.S LR14 {{ 'CR1' if short else cr.parts }} part_{{ tag }} ;;{% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 128 ; INC LR12 255 ;;
 INC LR12 1 ;;
 tile:
  SET LR1 CR0 ; SET LR4 LR5 ;;
  {% if stride == 2 %}ADD LR4 LR4 LR5 ;;{% endif %}
  {% if kh == 7 %}ADD LR4 LR4 LR4 ;;{% endif %}
  ADD LR14 LR4 {{ cr.input_rows }} ;;
  {% if kh == 7 %}
  SET LR6 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
  INC LR6 2 ; INC LR7 {{ in0_d3 }} ; INC LR13 255 ;;
  INC LR13 129 ;;
  gather7:
  LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
  LD.MULT.CYCLIC LR0 {{ cr.masks }} LR13 ;;
  {% for x in range(-3,4) %}
  SET LR8 LR5 ; SET LR9 LR4 ;;
  ADD LR8 LR8 LR5 ;;
  {% if x < 0 %}DEC LR8 {{ -x }} ; DEC LR9 {{ -2*x }} ;;{% elif x > 0 %}INC LR8 {{ x }} ; INC LR9 {{ 2*x }} ;;{% endif %}
  BLT.S LR8 CR0 zero7_{{ x+3 }} ;;
  BGE.S LR8 LR7 zero7_{{ x+3 }} ;;
  LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
  INC LR9 1 ;;
  LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
  B loaded7_{{ x+3 }} ;;
  zero7_{{ x+3 }}:
  LD.MULT.CYCLIC LR0 {{ cr.masks }} LR11 ;;
  LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ;;
  loaded7_{{ x+3 }}:
  {% for y in range(-3,4) %}
  SET LR10 CR0 ; SET LR15 LR11 ;;
  INC LR10 {{ y+4 }} ;;
  {% if y < 0 %}DEC LR15 {{ -y }} ;;{% elif y > 0 %}INC LR15 {{ y }} ;;{% endif %}
  LD.MULT R0 LR10 {{ cr.masks }} ;;
  MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
  MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR10 7 ;;
  INC LR1 1 ;;
  LD.MULT R0 LR10 {{ cr.masks }} ; SET LR15 LR12 ;;
  {% if y < 0 %}DEC LR15 {{ -y }} ;;{% elif y > 0 %}INC LR15 {{ y }} ;;{% endif %}
  MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
  MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR6 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR1 ;;
  INC LR1 1 ;;
  {% endfor %}
  {% endfor %}
  SET LR15 CR0 ;; INC LR15 224 ;; ADD LR15 LR15 LR15 ;; ADD LR4 LR4 LR15 ;;
  BLT.S LR4 LR14 gather7 ;;
   {% elif direct %}
   SET LR6 LR4 ; SET LR7 LR4 ; SET LR8 CR0 ;;
   DEC LR6 1 ; INC LR7 1 ; INC LR8 {{ in0_d3 }} ;;
   SUB LR6 LR6 LR8 ; SUB LR7 LR7 LR8 ; SUB LR4 LR4 LR8 ;;
   SUB LR14 LR14 LR8 ;;
   SET LR13 CR0 ; SET LR15 CR0 ; SET LR2 CR1 ;;
   SET LR10 CR0 ; DEC LR13 2 {% if in0_d3 > 1 %}; INC LR15 {{ in0_d3 - 1 }}{% endif %} ;;
   INC LR10 3 ; LD.MULT R0 LR10 {{ cr.masks }} ;;
   {% if in0_d3 > 1 %}
   BEQ LR5 CR0 direct_top_init ;;
   {% if (out0_d3 - 1) * stride == in0_d3 - 1 %}BEQ LR5 LR15 direct_bottom_init ;;{% endif %}
   {{ direct_gather('middle', true, true) }}
   {% endif %}
   direct_top_init:
   LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
   {% if in0_d3 == 1 %}LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ;;{% endif %}
   {{ direct_gather('top', false, in0_d3 > 1) }}
   {% if in0_d3 > 1 and (out0_d3 - 1) * stride == in0_d3 - 1 %}
   direct_bottom_init:
   LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ;;
   {{ direct_gather('bottom', true, false) }}
   {% endif %}
   gathered:
   {% elif dense and in0_d3 >= 16 %}
 SET LR6 LR5 ; SET LR7 LR5 ; SET LR8 {{ cr.tiles }} ;;
 DEC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
 SET LR13 CR1 ; SET LR15 CR0 ; SET LR10 LR11 ;;
 DEC LR15 1 ; DEC LR10 {{ in0_d3 + 2 }} ; DEC LR1 1 ;;
 SUB LR4 LR4 {{ cr.tiles }} ; SUB LR6 LR6 {{ cr.tiles }} ; SUB LR7 LR7 {{ cr.tiles }} ;;
 SUB LR14 LR14 {{ cr.tiles }} ;;
 {% if in0_d2 == pack %}
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ;;
 {{ dense_gather('single', false, false) }}
 {% else %}
 BEQ LR5 CR0 gather_top_init ;;
 BEQ LR5 LR8 gather_bottom_init ;;
 {{ dense_gather('middle', true, true) }}
 gather_top_init:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
 {{ dense_gather('top', false, true) }}
 gather_bottom_init:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ;;
 {{ dense_gather('bottom', true, false) }}
 {% endif %}
 gathered:
 {% else %}
 gather:
 SET LR10 CR0 ;;
 INC LR10 1 ;;
  {% if chunks == 2 and kh != 7 %}
 BEQ LR13 CR0 mask_start ;;
 INC LR10 15 ;;
 mask_start:
 {% endif %}
 {% if pack > 1 %}SET LR9 LR4 ;;{{ neighbors('narrow') }}{% endif %}
 {% for ky in [-1,0,1] %}{{ patches(ky) }}{% endfor %}
  {% if stride == 2 %}SET LR15 CR0 ;; INC LR15 {{ in0_d3 }} ;; ADD LR4 LR4 LR15 ;;{% else %}ADD LR4 LR4 {{ cr.tiles }} ;;{% endif %}
 BLT.S LR4 LR14 gather ;;
 {% endif %}

 SET LR2 LR5 ; SET LR5 CR0 ; SET LR6 LR3 ;;
 SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR8 125 ;;
 {% set tail = ntaps % 128 %}
 {% if tail > 3 %}INC LR9 {{ tail - 3 }} ;;{% elif tail == 2 %}DEC LR9 1 ;;{% endif %}
 channel:
 SET LR4 CR0 ; SET LR1 CR0 ;;
  {% for p in range(3) %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if p == 0 else 'ACC.ADD' }} ; INC LR5 1 ;;
 {% endfor %}
 {% if ntaps >= 128 %}
 {% if mixed %}
 leading_panels:
 {{ panel(128, 'leading', true) }}
 INC LR1 1 ; BLT.S LR1 CR1 leading_panels ;;
 {% endif %}
 panels:
 {{ panel(128, 'full') }}
 INC LR1 1 ;;
 BLT.S LR1 {{ cr.panels }} panels ;;
 {% endif %}
 {% if tail %}{{ panel(tail, 'tail') }}{% endif %}
  {% if chunks == 2 and kh != 7 %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if dense else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
  {% if chunks == 2 and kh != 7 %}
 B stored ;;
 store_full:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 stored:
 {% endif %}
 ADD LR6 LR6 {{ cr.tiles }} ;;
 BLT.S LR5 {{ cr.weight_rows }} channel ;;
 SET LR5 LR2 ;;
 INC LR5 1 ; INC LR3 1 ;;
  {% if chunks == 2 and kh != 7 %}
 BEQ LR13 CR0 first_chunk ;;
 SET LR13 CR0 ;;
 B next_tile ;;
 first_chunk:
 INC LR13 1 ;;
 next_tile:
 {% endif %}
 BLT.S LR5 {{ cr.tiles }} tile ;;
 HALT ;;
