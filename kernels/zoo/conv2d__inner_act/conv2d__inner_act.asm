{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set pack = 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 %}
{% set ntaps = (15 if not dense and (pack > 1 or chunks == 2) else 9) * cin %}

{# The cyclic window is [previous, current, next]. Missing rows are zero. #}
{% macro neighbors(tag) %}
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ; SET LR6 LR9 ; SET LR7 LR9 ; SET LR8 LR5 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR12 ; DEC LR6 1 ; INC LR7 1 ;;
 {% if pack == 1 %}
 {% if tag == 'top' %}DEC LR8 {{ chunks }} ;;{% elif tag == 'bottom' %}INC LR8 {{ chunks }} ;;{% endif %}
 {% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; BEQ LR8 CR0 no_prev_{{ tag }} ;;
 LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
 no_prev_{{ tag }}:
 INC LR8 1 ;;
 BGE.S LR8 {{ cr.tiles }} no_next_{{ tag }} ;;
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ;;
 no_next_{{ tag }}:
{% endmacro %}

{% macro sample(delta) %}
 SET LR15 LR11 ; LD.MULT R0 LR10 {{ cr.masks }} ;;
 {% if delta < 0 %}DEC LR15 {{ -delta }} ;;{% elif delta > 0 %}INC LR15 {{ delta }} ;;{% endif %}
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR10 1 ;;
 INC LR1 1 ;;
{% endmacro %}

{% macro patches(ky) %}
 {% if pack == 1 %}
 SET LR9 LR4 ; SET LR8 LR5 ;;
 {% if ky == -1 %}DEC LR9 {{ chunks }} ; DEC LR8 {{ chunks }} ;;{% elif ky == 1 %}INC LR9 {{ chunks }} ; INC LR8 {{ chunks }} ;;{% endif %}
 BLT.S LR8 CR0 zero_{{ ky+1 }} ;;
 BGE.S LR8 {{ cr.tiles }} zero_{{ ky+1 }} ;;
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

{# Each panel is stored as two residual components. Rewind the patch
   pointer between components, never rounding the accumulated output. #}
{% macro panel(n, tag) %}
  SET LR10 LR4 ;;
  {% for component in range(2) %}
  SET LR4 LR10 ; SET LR7 CR0 ;;
 LD.MULT R0 LR5 {{ cr.weights }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 ; INC LR5 1 ; DEC LR7 1 ;;
 {% if n > 1 %}
  mac_{{ tag }}_{{ component if not dense else 0 }}:
  MULT.RC.VE LR11 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 ; BLT.S LR7 {{ 'LR8' if n == 128 else 'LR9' }} mac_{{ tag }}_{{ component if not dense else 0 }} ;;
 {% endif %}
 MULT.RC.VE LR11 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
  {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 128 ; INC LR12 255 ;;
 INC LR12 1 ;;
 tile:
 SET LR1 CR0 ; SET LR4 LR5 ; ADD LR14 LR5 {{ cr.input_rows }} ;;
 {% if dense and in0_d3 >= 16 %}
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
 {% if chunks == 2 %}
 BEQ LR13 CR0 mask_start ;;
 INC LR10 15 ;;
 mask_start:
 {% endif %}
 {% if pack > 1 %}SET LR9 LR4 ;;{{ neighbors('narrow') }}{% endif %}
 {% for ky in [-1,0,1] %}{{ patches(ky) }}{% endfor %}
 ADD LR4 LR4 {{ cr.tiles }} ;;
 BLT.S LR4 LR14 gather ;;
 {% endif %}

 SET LR2 LR5 ; SET LR5 CR0 ; SET LR6 LR3 ;;
 SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR8 125 ;;
 {% set tail = ntaps % 128 %}
 {% if tail > 3 %}INC LR9 {{ tail - 3 }} ;;{% elif tail == 2 %}DEC LR9 1 ;;{% endif %}
  SET LR1 CR0 ;;
  {% for step in range((cout + 254) // 255) %}INC LR1 {{ [255, cout - step * 255]|min }} ;;{% endfor %}
  channel:
  SET LR4 CR0 ;;
 {% for p in range(2) %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if p == 0 else 'ACC.ADD' }} ; INC LR5 1 ;;
 {% endfor %}
 {% if ntaps >= 128 %}
  {% for p in range(ntaps // 128) %}
  {{ panel(128, 'full' ~ p) }}
  {% endfor %}
 {% endif %}
 {% if tail %}{{ panel(tail, 'tail') }}{% endif %}
 {% if chunks == 2 %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
  ACTIVATE.QUANTIZE identity {{ full if dense else cr.tail ~ '.L' }} {{ cr.scratch_qf }}.L {{ cr.spatial }} LR6 ;;
 {% if chunks == 2 %}
 B stored ;;
 store_full:
  ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.L {{ cr.spatial }} LR6 ;;
 stored:
 {% endif %}
  LD.MULT.CYCLIC LR6 {{ cr.spatial }} LR11 ; ADD LR14 LR6 {{ cr.residual_offset }} ;;
  MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.L ; ACC.SUB ;;
  ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.L {{ cr.spatial }} LR14 ;;
  ADD LR6 LR6 {{ cr.tiles }} ; DEC LR1 1 ; BGT.S LR1 CR1 channel ;;
 SET LR5 LR2 ;;
 INC LR5 1 ; INC LR3 1 ;;
 {% if chunks == 2 %}
 BEQ LR13 CR0 first_chunk ;;
 SET LR13 CR0 ;;
 B next_tile ;;
 first_chunk:
 INC LR13 1 ;;
 next_tile:
 {% endif %}
 BLT.S LR5 {{ cr.tiles }} tile ;;
  {# Transpose spatial rows into channel-lane rows. #}
  SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
  SET LR13 CR0 ;;
  transpose_tile:
  SET LR6 CR0 ; SET LR12 CR0 ;;
  {% if chunks == 2 %}INC LR12 128 ; BEQ LR13 CR0 transpose_width_ready ;;
  SET LR12 CR0 ;; INC LR12 {{ in0_d3 - 128 }} ;;
  transpose_width_ready: NOP ;;
  {% else %}INC LR12 {{ in0_d3 }} ;;
  {% endif %}
  transpose_pixel:
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 LR7 ;;
  ADDB LRD0 LR6 ;;
  {% for g in range((cout + 127) // 128) %}
  SET LR9 LR4 ;;
  {% for component in [1, 0] %}
  SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
  {% if component == 1 %}ADD LR4 LR4 {{ cr.residual_offset }} ;;{% else %}SET LR4 LR9 ;;
  {% endif %}
  SET LR5 CR0 ;; INC LR5 {{ [128, cout - g * 128]|min - 1 }} ;;
  MULT.RC.VE LR11 CR0 0 LR11 {{ full }} {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
  transpose_channel_{{ g }}_{{ component }}:
  LD.MULT.CYCLIC LR4 {{ cr.spatial }} LR11 ;;
  MULT.RC.VE LR11 CR1 0 LR11 {{ full }} {{ cr.scratch_qf }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 {{ cr.tiles }} ;;
  ADDBI LRD2 1 ; INC LR8 1 ; BLT.S LR8 LR5 transpose_channel_{{ g }}_{{ component }} ;;
  {% if component == 1 %}
  ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.L {{ cr.patches }} LR11 ;;
  {% else %}
  LD.MULT.CYCLIC LR11 {{ cr.patches }} LR11 ;;
  MULT.RC.VE LR11 CR1 0 LR11 {{ full }} {{ cr.scratch_qf }}.L ; ACC.ADD ;;
  ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
  {% endif %}
  {% endfor %}
  INC LR10 1 ;;
  {% endfor %}
  INC LR6 1 ;; BLT.S LR6 LR12 transpose_pixel ;;
  INC LR7 1 ;;
  {% if chunks == 2 %}BEQ LR13 CR0 transpose_first ;;
  SET LR13 CR0 ; B transpose_advance ;;
  transpose_first: INC LR13 1 ;;
  transpose_advance:
  {% endif %}
  BLT.S LR7 {{ cr.tiles }} transpose_tile ;;
  HALT ;;
