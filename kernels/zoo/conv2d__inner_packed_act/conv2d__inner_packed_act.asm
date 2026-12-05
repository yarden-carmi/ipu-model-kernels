{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set wide = in0_d3 > 128 and in0_d3 % 32 == 0 and in0_d2 % 4 == 0 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 %}
{% set ntaps = (15 if not wide and not dense and (pack > 1 or chunks == 2) else 9) * cin %}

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

{# Wide planes are contiguous, with a group of four scanlines aligned
   to physical rows. Resolve each vertical displacement into a physical
   row displacement and a cyclic lane displacement. #}
{% macro wide_gather(ky) %}
 {% set shift = ky * in0_d3 %}
 {% set row = (shift + 64) // 128 %}
 {% set lane = shift - 128 * row %}
 {% for slot, offset in [(0,-1),(1,0),(2,1)] %}
 {% if offset == 0 or (offset < 0 and lane <= 0) or (offset > 0 and lane >= 0) %}
 SET LR8 LR5 ; SET LR9 LR4 ;;
 {% set step = row + offset %}
 {% if step %}{{ 'INC' if step > 0 else 'DEC' }} LR8 {{ step|abs }} ; {{ 'INC' if step > 0 else 'DEC' }} LR9 {{ step|abs }} ;;{% endif %}
 BLT.S LR8 CR0 wide_zero_{{ ky+1 }}_{{ slot }} ;;
 BGE.S LR8 {{ cr.tiles }} wide_zero_{{ ky+1 }}_{{ slot }} ;;
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ ['LR0','LR11','LR12'][slot] }} ; B wide_loaded_{{ ky+1 }}_{{ slot }} ;;
 wide_zero_{{ ky+1 }}_{{ slot }}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} {{ ['LR0','LR11','LR12'][slot] }} ;;
 wide_loaded_{{ ky+1 }}_{{ slot }}:
 {% endif %}
 {% endfor %}
 {% for kx in [-1,0,1] %}{{ sample(lane+kx) }}{% endfor %}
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
 {% if not dense and not wide %}SET LR10 LR4 ; SET LR14 CR0 ;;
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
 {% if not dense and not wide %}INC LR14 1 ;;
 BLT.S LR14 {{ cr.parts }} part_{{ tag }} ;;{% endif %}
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
 {% if wide %}
 ADD LR10 LR10 LR13 ;;
 {% elif chunks == 2 %}
 BEQ LR13 CR0 mask_start ;;
 INC LR10 15 ;;
 mask_start:
 {% endif %}
 {% if pack > 1 %}SET LR9 LR4 ;;{{ neighbors('narrow') }}{% endif %}
 {% for ky in [-1,0,1] %}{{ wide_gather(ky) if wide else patches(ky) }}{% endfor %}
 ADD LR4 LR4 {{ cr.tiles }} ;;
 BLT.S LR4 LR14 gather ;;
 {% endif %}

 SET LR2 LR5 ; SET LR5 CR0 ; SET LR6 LR3 ;;
 SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR8 125 ;;
 {% set tail = ntaps % 128 %}
 {% if tail > 3 %}INC LR9 {{ tail - 3 }} ;;{% elif tail == 2 %}DEC LR9 1 ;;{% endif %}
 channel:
 SET LR4 CR0 ; SET LR1 CR0 ;;
 {% for p in range(2) %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if p == 0 else 'ACC.ADD' }} ; INC LR5 1 ;;
 {% endfor %}
 {% if ntaps >= 128 %}
 panels:
 {{ panel(128, 'full') }}
 INC LR1 1 ;;
 BLT.S LR1 {{ cr.panels }} panels ;;
 {% endif %}
 {% if tail %}{{ panel(tail, 'tail') }}{% endif %}
 {% if chunks == 2 and not wide %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if dense or wide else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 {% if chunks == 2 and not wide %}
 B stored ;;
 store_full:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 stored:
 {% endif %}
 ADD LR6 LR6 {{ cr.tiles }} ;;
 BLT.S LR5 {{ cr.weight_rows }} channel ;;
 SET LR5 LR2 ;;
 INC LR5 1 ; INC LR3 1 ;;
 {% if wide %}
 SET LR8 CR0 ; INC LR13 9 ;;
 INC LR8 {{ 9 * (4 * in0_d3 // 128) }} ;;
 BLT.S LR13 LR8 wide_next_tile ;;
 SET LR13 CR0 ;;
 wide_next_tile:
 {% elif chunks == 2 %}
 BEQ LR13 CR0 first_chunk ;;
 SET LR13 CR0 ;;
 B next_tile ;;
 first_chunk:
 INC LR13 1 ;;
 next_tile:
 {% endif %}
 BLT.S LR5 {{ cr.tiles }} tile ;;
 HALT ;;
