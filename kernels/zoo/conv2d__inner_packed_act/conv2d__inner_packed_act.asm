{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full_prefix ~ '.L' %}
{% set tail_ds = cr.tail_prefix ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d3 >= 16 and in0_d2 % candidate == 0 else 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 %}
{% set narrow = dense and in0_d3 == 16 %}
{% set tiles = cr.tiles_prefix ~ ('.L' if narrow else '') %}
{% set input_rows = cr.rows_prefix ~ ('.L' if narrow else '') %}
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
 BGE.S LR8 {{ tiles }} no_next_{{ tag }} ;;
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
 BGE.S LR8 {{ tiles }} zero_{{ ky+1 }} ;;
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
 {% if prev %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; ADD LR6 LR6 {{ tiles }} ;;{% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11 ; SET LR9 LR10 ; ADD LR4 LR4 {{ tiles }} ;;
 {% for ky in range(3) %}
 {% for kx in range(3) %}
 MULT.RC.VE LR9 CR1 0 {{ ['LR13', 'LR0', 'LR15'][kx] }} {{ tail_ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR9 {{ in0_d3 - 2 if ky and kx == 0 else 1 }}
 {%- if next and ky == 0 and kx == 0 %} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; ADD LR7 LR7 {{ tiles }}{% endif %}
 {%- if ky == 2 and kx == 2 %} ; BLT.S LR4 LR14 gather_{{ tag }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 B gathered ;;
{% endmacro %}

{# Each panel is stored as two residual components. Rewind the patch
   pointer between components, never rounding the accumulated output. #}
{% macro panel(n, tag) %}
 {% if not dense or narrow %}SET LR10 LR4 ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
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
 {% if not dense or narrow %}INC LR14 1 ;;
 BLT.S LR14 CR1 part_{{ tag }} ;;{% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR13 CR0 ;;
 tile:
 SET LR11 CR0 ;;
 INC LR11 128 ;;
 SET LR12 LR11 ;;
 INC LR12 128 ;;
 SET LR1 CR0 ; SET LR4 LR5 ; ADD LR14 LR5 {{ input_rows }} ;;
 {% if dense and in0_d3 >= 16 %}
 SET LR6 LR5 ; SET LR7 LR5 ; SET LR8 {{ tiles }} ;;
 DEC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
 SET LR13 CR1 ; SET LR15 CR0 ; SET LR10 LR11 ;;
 DEC LR15 1 ; DEC LR10 {{ in0_d3 + 2 }} ; DEC LR1 1 ;;
 SUB LR4 LR4 {{ tiles }} ; SUB LR6 LR6 {{ tiles }} ; SUB LR7 LR7 {{ tiles }} ;;
 SUB LR14 LR14 {{ tiles }} ;;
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
 ADD LR4 LR4 {{ tiles }} ;;
 BLT.S LR4 LR14 gather ;;
 {% endif %}

 SET LR2 LR5 ; SET LR5 CR0 ; SET LR6 LR3 ;;
 SET LR12 CR0 ;;
 {% for _ in range(out0_d2 // 128) %}INC LR12 128 ;;{% endfor %}
 {% if out0_d2 % 128 %}INC LR12 {{ out0_d2 % 128 }} ;;{% endif %}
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
 BLT.S LR1 {{ cr.panels_prefix }}.L panels ;;
 {% endif %}
 {% if tail %}{{ panel(tail, 'tail') }}{% endif %}
 {% if chunks == 2 %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
 {% if dense %}
 {# Clear each emitted scanline, so the next prefix quantizes only one scanline. #}
 {% set prefixes = [cr.full_prefix ~ '.H', cr.tail_prefix ~ '.H', cr.store_width ~ '.H', cr.panels_prefix ~ '.H', cr.tiles_prefix ~ '.H', cr.rows_prefix ~ '.H'] %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR14 LR4 ; SET LR7 CR0 ;;
 {% if narrow %}
 {# Build the little-endian byte indices [0,1,2,3,4,5,6,7]. #}
 {% for reg, digits in [('LR10', [3,2,1,0]), ('LR11', [7,6,5,4])] %}
 SET {{ reg }} CR0 ;;
 {% for byte in digits %}
 {% if not loop.first %}{% for i in range(8) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}{% endif %}
 {% if byte %}INC {{ reg }} {{ byte }} ;;{% endif %}
 {% endfor %}
 {% endfor %}
 {% endif %}
 {% for i in range(1, pack) %}
 {% if narrow %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 0 ;;
 MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD10 0 ; ADDBI LRD10 8
 {% else %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 {{ 'on' if in0_d3 == 32 else 'off' }} on LR7
 {% endif %}
 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if loop.last else prefixes[i-1] }} {{ cr.qf_out0 }}.L {{ cr.patches }} LR14 ;;
 {% if not loop.last %}INC LR14 1 ; {{ 'ADDBI LRD10 8' if narrow else 'INC LR7 1' }} ;;{% endif %}
 {% endfor %}
 SET LR10 CR0 ; SET LR14 LR6 ; DEC LR4 1 ;;
 {% if narrow %}SET LR11 CR0 ;;
 INC LR11 128 ;;{% endif %}
 SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR7 {{ cr.masks }} LR11 ; INC LR7 10 ;;
 {% for i in range(1, pack) %}
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR10 {{ in0_d3 }} ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ;;
 {% endfor %}
 {% else %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 {% endif %}
 {% if chunks == 2 %}
 B stored ;;
 store_full:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 stored:
 {% endif %}
 ADD LR6 LR6 LR12 ;;
 BLT.S LR5 {{ cr.weight_rows }} channel ;;
 SET LR5 LR2 ;;
 INC LR5 1 ; INC LR3 {{ pack }} ;;
 {% if chunks == 2 %}
 BEQ LR13 CR0 first_chunk ;;
 SET LR13 CR0 ;;
 B next_tile ;;
 first_chunk:
 INC LR13 1 ;;
 next_tile:
 {% endif %}
 BLT.S LR5 {{ tiles }} tile ;;
 HALT ;;
