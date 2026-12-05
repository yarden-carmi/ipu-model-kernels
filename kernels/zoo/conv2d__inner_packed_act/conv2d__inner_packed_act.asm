{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 %}
{% set flat = in0_d3 > 128 and in0_d3 % 32 == 0 and in0_d2 % 4 == 0 %}
{% set phase_count = in0_d3 // (128 if in0_d3 % 128 == 0 else 64 if in0_d3 % 64 == 0 else 32 if in0_d3 % 32 == 0 else 16) %}
{% set ntaps = (15 if not flat and not dense and (pack > 1 or chunks == 2) else 9) * cin %}
{% set direct = false %}
{% set rotate = chunks == 1 and pack > 1 and not dense %}
{% set wide = chunks == 1 and pack == 1 %}
{% set pipelined = direct and cin <= 70 %}
{% set single = true %}

{% if direct %}
{# A coefficient panel contains whole 3x3 filters (14 per full panel).
   Read the three spatial rows directly into slots 0, 1, 2. For paired
   rows a vertical shift spans two slots; horizontal masks cut each half. #}
{% macro taps(top, bottom, preload, loop, tag, bank=0, step=1, nextbank=-1, store=false) %}
 {% for k in range(9) %}
 {% set x = k % 3 %}
 {% set d = step if k == 0 else 1 %}
 MULT.RC.VE LR6 LR8 0 {{ ['LR4','LR0','LR5'][x] }} {{ cr.tail }}.L {{ qi }} ; ACC.ADD {% if d %}; {{ 'DEC' if d < 0 else 'INC' }} LR8 {{ d|abs }}{% endif %}
 {%- if k == 0 %} ; {{ 'SUB LR6 LR0 CR1' if pack == 1 else 'DEC LR6 130' }}{% else %} ; INC LR6 {{ (126 if pack == 1 else 62) if x == 0 else 1 }}{% endif %}
 {%- if k == 0 and not bottom %} ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR2 ; ADD LR11 LR11 {{ cr.tiles }}{% endif %}
 {%- if k == 6 and nextbank >= 0 %} ; INC LR7 1 ; LD.MULT R{{ nextbank }} LR7 {{ cr.weights }}{% endif %}
 {%- if k == 7 and preload and not top %} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.tiles }}{% endif %}
 {%- if k == 8 and preload %} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR1 ; ADD LR9 LR9 {{ cr.tiles }}{% endif %}
 {%- if k == 8 and loop %} ; BLT.S LR8 {{ 'LR15' if bank else 'LR14' }} {{ tag }}{% endif %}
 {%- if k == 8 and store %} ; INC LR7 1{% endif %} ;;
 {% endfor %}
{% endmacro %}

{% macro stream_panels(top, bottom, tag) %}
 {% for p in range((cin + 13) // 14) %}
 {% set count = [14, cin - 14*p]|min %}
 {% set bank = p % 2 %}
 {% set step = 128*bank + 9*(14-count) - (-1 if p == 0 else 128*(1-bank)+125) %}
 {% set last = (p+1)*14 >= cin %}
 {% set label = tag ~ '_p' ~ p %}
 {% if count > 1 %}
 {{ taps(top, bottom, true, false, label, bank, step) }}
 {% if count > 2 %}
 {{ label }}:
 {{ taps(top, bottom, true, true, label, bank) }}
 {% endif %}
 {% endif %}
 {{ taps(top, bottom, not last, false, label, bank, step if count == 1 else 1, 1-bank if not last else -1, last) }}
 {% endfor %}
{% endmacro %}

{% macro panel_direct(n, top, bottom, tag) %}
 SET LR8 LR5 ; SET LR6 {{ 'LR2' if pack == 1 else 'LR1' }} ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 {% if not top %}LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.tiles }} ;;{% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR1 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR7 1 ; INC LR6 {{ 1 if pack == 1 else 65 }} ;;
 {% if n > 1 %}
 {{ tag }}:
 {{ taps(top, bottom, true, n > 2, tag) }}
 {% endif %}
 {{ taps(top, bottom, false, false, tag) }}
{% endmacro %}

{% macro direct_tile(top, bottom, tag) %}
 direct_{{ tag }}:
 {% if top %}LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;{% endif %}
 {% if bottom %}LD.MULT.CYCLIC LR0 {{ cr.masks }} LR2 ;;{% endif %}
 SET LR7 LR0 ; SUB LR13 LR12 {{ cr.tiles }} ;;
 channel_{{ tag }}:
 SET LR9 LR12 ; SET LR10 LR12 ; SET LR11 LR12 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR3 ;;
 SUB LR9 LR9 {{ cr.tiles }} ; SUB LR10 LR10 {{ cr.tiles }} ; SUB LR11 LR11 {{ cr.tiles }} ;;
 DEC LR10 1 ; INC LR11 1 ;;
 MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR3 ; INC LR7 1 ;;
 {% if pipelined %}
 MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ; SET LR8 LR5 ; SET LR6 {{ 'LR2' if pack == 1 else 'LR1' }} ;;
 {% if not top %}LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.tiles }} ;;{% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR1 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR6 {{ 1 if pack == 1 else 65 }} ;;
 {{ stream_panels(top, bottom, tag) }}
 {% else %}
 MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
 {% if cin >= 14 %}
 SET LR15 LR0 ; SET LR14 LR0 ;;
 INC LR14 115 ;;
 panels_{{ tag }}:
 {{ panel_direct(14, top, bottom, tag ~ '_full') }}
 INC LR15 1 ;;
 BLT.S LR15 {{ cr.panels }} panels_{{ tag }} ;;
 {% endif %}
 {% if cin % 14 %}
 SET LR14 LR0 ;;
 {% if cin % 14 > 2 %}INC LR14 {{ 9 * (cin % 14 - 1) - 2 }} ;;{% endif %}
 {{ panel_direct(cin % 14, top, bottom, tag ~ '_tail') }}
 {% endif %}
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; ADD LR13 LR13 {{ cr.tiles }} ; BLT.S LR7 {{ cr.weight_rows }} channel_{{ tag }} ;;
 INC LR12 1 ;;
 B direct_dispatch ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 INC LR1 128 ; INC LR2 255 ; SET LR3 CR0 ;;
 INC LR2 1 ; INC LR3 255 ; SET LR4 CR1 ;;
 INC LR3 129 ; SET LR5 CR0 ; SET LR12 CR0 ;;
 DEC LR5 1 ;;
 {% if pipelined %}
 SET LR14 CR0 ; SET LR15 CR0 ;;
 INC LR14 115 ; INC LR15 243 ;;
 {% endif %}
 {% if in0_d2 == pack %}
 {{ direct_tile(true, true, 'single') }}
 direct_dispatch:
 HALT ;;
 {% else %}
 B direct_top ;;
 direct_dispatch:
 BGE.S LR12 {{ cr.tiles }} direct_done ;;
 SET LR6 {{ cr.tiles }} ;;
 DEC LR6 1 ;;
 BEQ LR12 LR6 direct_bottom ;;
 {{ direct_tile(false, false, 'middle') }}
 {{ direct_tile(true, false, 'top') }}
 {{ direct_tile(false, true, 'bottom') }}
 direct_done:
 HALT ;;
 {% endif %}

{% else %}

{# Rotate a single physical row before a hardware-aligned spatial shift.
   Duplicate the row in slots 1/2 so no other row's scale enters the rotation. #}
{% macro rotated_row(ptr, delta, mask) %}
 {% set aligned = ((delta + 8) // 16) * 16 %}
 {% set rem = delta - aligned %}
 LD.MULT.CYCLIC {{ ptr }} {{ cr.in0 if ptr != 'LR0' else cr.masks }} LR11 ; SET LR15 LR11 ;;
 LD.MULT.CYCLIC {{ ptr }} {{ cr.in0 if ptr != 'LR0' else cr.masks }} LR12 ;;
 {% for i in range(0, rem|abs, 3) %}
 {% set d = [3, (rem|abs) - i]|min * (1 if rem > 0 else -1) %}
 SET LR15 {{ 'LR11' if d > 0 else 'LR12' }} ;;
 {{ 'INC' if d > 0 else 'DEC' }} LR15 {{ d|abs }} ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR2 ;;
 LD.MULT.CYCLIC LR2 {{ cr.patches }} LR11 ;;
 LD.MULT.CYCLIC LR2 {{ cr.patches }} LR12 ;;
 {% endfor %}
 {% for x in [-1,0,1] %}
 SET LR15 {{ 'LR11' if aligned+x >= 0 else 'LR12' }} ; LD.MULT R0 LR10 {{ cr.masks }} ;;
 {% if aligned+x %}{{ 'INC' if aligned+x > 0 else 'DEC' }} LR15 {{ (aligned+x)|abs }} ;;{% endif %}
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ; INC LR10 {{ mask }} ;;
 {% endfor %}
{% endmacro %}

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
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR10 1{% if flat %} ; INC LR1 1{% endif %} ;;
 {% if not flat %}INC LR1 1 ;;{% endif %}
{% endmacro %}

{% macro flat_load(offset, slot, tag) %}
 {% if offset == 0 %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ slot }} ;;
 {% else %}
 SET LR6 LR4 ; SET LR8 LR5 ;;
 {% if offset < 0 %}DEC LR6 {{ -offset }} ; DEC LR8 {{ -offset }} ;;{% else %}INC LR6 {{ offset }} ; INC LR8 {{ offset }} ;;{% endif %}
 {% if offset < 0 %}BLT.S LR8 CR0 flat_zero_{{ tag }} ;;{% else %}BGE.S LR8 {{ cr.tiles }} flat_zero_{{ tag }} ;;{% endif %}
 LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ slot }} ; B flat_loaded_{{ tag }} ;;
 flat_zero_{{ tag }}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} {{ slot }} ;;
 flat_loaded_{{ tag }}:
 {% endif %}
{% endmacro %}

{% macro flat_samples(ky) %}
 {% set center = (ky * in0_d3 + 64) // 128 %}
 {% set shift = ky * in0_d3 - center * 128 %}
 {% if shift <= 0 %}{{ flat_load(center-1, 'LR0', (ky+1) ~ '_prev') }}{% endif %}
 {{ flat_load(center, 'LR11', (ky+1) ~ '_cur') }}
 {% if shift >= 0 %}{{ flat_load(center+1, 'LR12', (ky+1) ~ '_next') }}{% endif %}
 {% for kx in [-1,0,1] %}{{ sample(shift+kx) }}{% endfor %}
{% endmacro %}

{# Four rolling slots cover the in-plane window when the vertical pitch is
   just under two hardware rows. Replace the oldest slot for the last tap. #}
{% macro flat_interior() %}
 SET LR6 LR4 ; SET LR10 LR13 ;;
 DEC LR6 3 ;;
 {% for slot in ['LR0', 'LR11', 'LR12', 'LR7'] %}
 INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ slot }} ;;
 {% endfor %}
 {% for ky in [-1,0,1] %}
 {% set shift = (ky * in0_d3 + 64) % 128 - 64 %}
 {% if ky == 1 %}INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;{% endif %}
 SET LR15 {{ 'LR12' if ky == 0 else 'LR0' }} ; LD.MULT R0 LR10 {{ cr.masks }} ;;
 {% if shift < 2 %}DEC LR15 {{ 2-shift }} ;;{% else %}INC LR15 {{ shift-2 }} ;;{% endif %}
 {% for kx in [-1,0,1] %}
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR10 1 ; INC LR15 1 ; INC LR1 1
 {%- if kx != 1 %} ; LD.MULT R0 LR10 {{ cr.masks }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}

{% macro patches(ky) %}
 {% if wide %}
 SET LR9 LR4 ; SET LR8 LR5 ; SET LR15 LR11 ;;
 DEC LR15 2 {% if ky %}; {{ 'INC' if ky > 0 else 'DEC' }} LR9 1 ; {{ 'INC' if ky > 0 else 'DEC' }} LR8 1 {% endif %} ;;
 {% if ky %}
 {{ 'BLT.S LR8 CR0' if ky < 0 else 'BGE.S LR8 ' ~ cr.tiles }} wide_zero_{{ky+1}} ;;
 {% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ; B wide_loaded_{{ky+1}} ;;
 {% if ky %}
 wide_zero_{{ky+1}}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR11 ;;
 {% endif %}
 wide_loaded_{{ky+1}}:
 LD.MULT R0 LR10 {{ cr.masks }} ;;
 {% for x in range(3) %}
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR15 1 {% if not loop.last %}; LD.MULT R0 LR10 {{ cr.masks }}{% endif %} ; INC LR10 1 ;;
 {% endfor %}
 {% elif rotate %}
 {{ rotated_row('LR4', ky * in0_d3, 2 if ky else 1) }}
 {% if ky %}
 SET LR9 LR4 ; SET LR8 LR5 ; DEC LR10 5 ;;
 {{ 'INC' if ky > 0 else 'DEC' }} LR9 1 ; {{ 'INC' if ky > 0 else 'DEC' }} LR8 1 ;;
 {{ 'BLT.S LR8 CR0' if ky < 0 else 'BGE.S LR8 ' ~ cr.tiles }} spill_zero_{{ky+1}} ;;
 {{ rotated_row('LR9', ky * (in0_d3 + 128 - pack * in0_d3), 2) }}
 B spill_done_{{ky+1}} ;;
 spill_zero_{{ky+1}}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR11 ; INC LR10 6 ;;
 {% for x in range(3) %}
 MULT.RC.VE LR11 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ;;
 {% endfor %}
 spill_done_{{ky+1}}:
 DEC LR10 1 ;;
 {% endif %}
 {% else %}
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
 {% endif %}
{% endmacro %}

{# For dense tiles with hardware-sized partitions, cut horizontal edges in
   MULT and load zero vertical neighbors once per boundary tile. The row,
   window, and patch cursors are advanced before their operands are read. #}
{% macro dense_gather(tag, prev, next) %}
 gather_{{ tag }}:
 {% if prev %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; ADD LR6 LR6 {{ cr.tiles }} ;;{% endif %}
  {% if wide and next %}LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; ADD LR7 LR7 {{ cr.tiles }} ;;{% endif %}
  LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR11 ; SET LR9 LR10 ; ADD LR4 LR4 {{ cr.tiles }} ;;
  {% if wide %}SET LR8 CR0 ;; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.masks }} ;;{% endif %}
 {% for ky in range(3) %}
 {% for kx in range(3) %}
  {% if wide %}
  MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR9 {{ 126 if ky and kx == 0 else 1 }}
  {%- if ky != 2 or kx != 2 %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.masks }}{% endif %}
  {% else %}
  MULT.RC.VE LR9 CR1 0 {{ ['LR13', 'LR0', 'LR15'][kx] }} {{ cr.tail }}.L {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR9 {{ in0_d3 - 2 if ky and kx == 0 else 1 }}
  {%- if next and ky == 0 and kx == 0 %} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ; ADD LR7 LR7 {{ cr.tiles }}{% endif %}
  {% endif -%}
 {%- if ky == 2 and kx == 2 %} ; BLT.S LR4 LR14 gather_{{ tag }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 B gathered ;;
{% endmacro %}

{# Each panel is stored as two residual components. Rewind the patch
   pointer between components, never rounding the accumulated output. #}
{% macro panel(n, tag) %}
 {% if not dense and not flat and not single %}SET LR10 LR4 ; SET LR14 CR0 ;;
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
 {% if not dense and not flat and not single %}INC LR14 1 ;;
 BLT.S LR14 {{ cr.parts }} part_{{ tag }} ;;{% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 128 ; INC LR12 255 ;;
 INC LR12 1 ;;
 {% if flat %}INC LR13 1 ;;{% endif %}
 tile:
 SET LR1 CR0 ; SET LR4 LR5 ; ADD LR14 LR5 {{ cr.input_rows }} ;;
 {% if rotate %}SET LR2 {{ cr.taps }} ;;{% endif %}
 {% if flat %}
 DEC LR1 1 ;;
 {% if 208 <= in0_d3 < 256 %}
 {# LR7 is also used by the MAC loop, so restore the fourth slot here. #}
 SET LR7 LR12 ; SET LR8 LR5 ;;
 INC LR7 128 ; DEC LR8 2 ;;
 BLT.S LR8 CR0 flat_gather ;;
 INC LR8 4 ;;
 BGE.S LR8 {{ cr.tiles }} flat_gather ;;
 flat_inner_loop:
 {{ flat_interior() }}
 ADD LR4 LR4 {{ cr.tiles }} ;;
 BLT.S LR4 LR14 flat_inner_loop ;;
 B flat_gathered ;;
 {% endif %}
 flat_gather:
 SET LR10 LR13 ;;
 {% for ky in [-1,0,1] %}{{ flat_samples(ky) }}{% endfor %}
 ADD LR4 LR4 {{ cr.tiles }} ;;
 BLT.S LR4 LR14 flat_gather ;;
 flat_gathered:
 SET LR13 LR10 ; SET LR14 CR0 ;;
 INC LR14 {{ 1 + 9 * phase_count }} ;;
 BLT.S LR13 LR14 flat_phase_ready ;;
 SET LR13 CR1 ;;
 flat_phase_ready:
  {% elif wide or (dense and in0_d3 >= 16) %}
 SET LR6 LR5 ; SET LR7 LR5 ; SET LR8 {{ cr.tiles }} ;;
 DEC LR6 1 ; INC LR7 1 ; DEC LR8 1 ;;
 SET LR13 CR1 ; SET LR15 CR0 ; SET LR10 LR11 ;;
  DEC LR15 1 ; DEC LR10 {{ (128 if wide else in0_d3) + 2 }} ; DEC LR1 1 ;;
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
  {% if pack > 1 and not rotate %}SET LR9 LR4 ;;{{ neighbors('narrow') }}{% endif %}
 {% for ky in [-1,0,1] %}{{ patches(ky) }}{% endfor %}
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
 {% if chunks == 2 and not flat %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if dense else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 {% if chunks == 2 and not flat %}
 B stored ;;
 store_full:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 stored:
 {% endif %}
 ADD LR6 LR6 {{ cr.tiles }} ;;
 BLT.S LR5 {{ cr.weight_rows }} channel ;;
 SET LR5 LR2 ;;
 INC LR5 1 ; INC LR3 1 ;;
 {% if chunks == 2 and not flat %}
 BEQ LR13 CR0 first_chunk ;;
 SET LR13 CR0 ;;
 B next_tile ;;
 first_chunk:
 INC LR13 1 ;;
 next_tile:
 {% endif %}
 BLT.S LR5 {{ cr.tiles }} tile ;;
 HALT ;;
{% endif %}
