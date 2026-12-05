{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 and in0_d3 % 16 == 0 %}
{% set ntaps = (15 if not dense and chunks == 2 else 9) * cin %}
{% set direct = pack == 1 and chunks == 1 and cin <= 126 %}
{% set wide_pack = in0_d3 == 112 and cin == 64 and in0_d2 % 8 == 0 and in0_d2 <= 120 and cout <= 85 %}
{% set half = '.L' if wide_pack else '' %}
{% set tiles = cr.tile_ds ~ half %}
{% set input_rows = cr.input_ds ~ half %}
{% set weight_rows = cr.weight_ds ~ half %}
{% set parts = cr.part_ds ~ half %}
{% set panels = cr.panel_ds ~ half %}

{% if wide_pack %}

{# The two sources in a straddling cyclic window retain independent scales.
   One source starts at column 16, the other at column zero. Seven different
   windows cover eight output rows, with two seam bits cut by each tap mask. #}
{% macro pair(p, final) %}
 {% set idx = 'LR10' if p % 2 else 'LR9' %}
 {% for ch in range(2) %}
 {% for k in range(9) %}
 {% set x = k % 3 %}
 {% set bank = (ch+k//3) % 2 %}
 {% set load = not (p == 4 and final and ch == 1 and k >= 7) %}
 MULT.RC.VE LR{{ 5+x }} {{ idx }} {{ [1,0,2][x] }} LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC {{ idx }} 1 ; INC.MODP2 LR{{ 5+x }} LR3 9
 {% if x == 1 and load %}; INC LR1 2 ; LD.MULT.CYCLIC LR1 {{ cr.patches }} {{ 'LR3' if bank else 'LR0' }}{% endif %}
 {% if x == 2 and load %}; INC LR2 2 ; LD.MULT.CYCLIC LR2 {{ cr.patches }} {{ 'LR12' if bank else 'LR4' }}{% endif %}
 {% if final and ch == 1 and p < 4 %}
 {% set next = 'LR9' if p % 2 else 'LR10' %}
 {% if k == 0 %}; SET {{ next }} {{ 'LR0' if p % 2 else 'LR4' }}{% endif %}
 {% if k == 3 %}; DEC {{ next }} 1{% endif %}
 {% if k == 6 %}; INC LR8 1 ; LD.MULT {{ 'R0' if p % 2 else 'R1' }} LR8 {{ cr.weights }}{% endif %}
 {% endif %}
 {% if p == 4 and final and ch == 1 %}
 {% if k == 6 %}; ADD LR1 LR14 CR1{% endif %}
 {% if k == 7 %}; INC.MODP2 LR1 CR0 3{% endif %}
 {% if k == 8 %}; BR LR1{% endif %}
 {% endif %}
 {% if not final and ch == 1 and k == 8 %}; BLT.S {{ idx }} LR13 packed_panel_{{ p }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}

{% macro zero_mul() %}MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }}{% endmacro %}

{% macro packed_path() %}
 packed_init:
 SET LR0 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
 INC LR4 128 ; INC LR11 255 ; SET LR14 CR0 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ; INC LR11 129 ; SET LR6 CR0 ;;
 {{ zero_mul() }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.patches }} LR11 ; SET LR7 CR0 ;;
 INC LR6 16 ; INC LR7 10 ; INC LR11 1 ;;

{% macro packed_gather(tag, top, bottom) %}
 SET LR13 LR14 ; SET LR10 CR0 ; SET LR2 CR0 ;;
 {% if not top %}DEC LR13 1 ;{% endif %} DEC LR10 1 ; INC LR2 63 ;;
 gather_pack_{{ tag }}:
 LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR4 ;;
 {% for y in range(3) %}
 MULT.RC.VE LR9 {{ 'CR0' if top and y == 0 else 'CR1' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR10 ; INC LR10 1 {% if not ((top and y == 0) or (bottom and y == 2)) %}; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR4{% endif %} ;;
 MULT.RC.VE LR4 {{ 'CR0' if bottom and y == 2 else 'CR1' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.patches }} LR10 ; INC LR10 1 {% if y == 2 %}; INC LR13 {{ in0_d2 - (2 if top or bottom else 3) }} ; DEC LR2 1 ; BLT.S CR0 LR2 gather_pack_{{ tag }}{% endif %} ;;
 {% endfor %}
 B packed_compute ;;
{% endmacro %}

 packed_tile:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ; SET LR9 CR0 ; SET LR2 {{ tiles }} ;;
 INC LR9 112 ; DEC LR2 2 ; BEQ LR14 CR0 packed_gather_top ;;
 BEQ LR14 LR2 packed_gather_bottom ;;
 {{ packed_gather('middle', false, false) }}
 packed_gather_top:
 {{ packed_gather('top', true, false) }}
 packed_gather_bottom:
 {{ packed_gather('bottom', false, true) }}
 packed_compute:
 LD.MASK LR7 {{ cr.masks }} ; SET LR8 {{ weight_rows }} ; SET LR15 {{ weight_rows }} ;;
 {% for i in range((6*cout+254)//255) %}INC LR15 {{ [255,6*cout-255*i]|min }} ;;
 {% endfor %}
 packed_channel:
 INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ; SET LR1 LR0 ; SET LR2 CR1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ; SET LR3 LR4 ; SET LR12 LR4 ;;
 LD.MULT.CYCLIC LR1 {{ cr.patches }} LR3 ; INC LR3 128 ; INC LR12 255 ; SET LR13 CR0 ;;
 LD.MULT.CYCLIC LR2 {{ cr.patches }} LR12 ; INC LR12 1 ; INC LR13 106 ; SET LR9 LR0 ;;
 DEC LR9 1 ; SUB LR5 LR6 CR1 ; ADD LR7 LR6 CR1 ;;
 {% for p in range(5) %}
 {% if p %}{{ 'INC' if p % 2 else 'DEC' }} LR13 {{ 182 if p == 4 else 128 }} ;;{% endif %}
 packed_panel_{{ p }}:
 {{ pair(p, false) }}
 {{ pair(p, true) }}
 {% endfor %}

 {% set ds = [cr.full ~ '.H', cr.tile_ds ~ '.H', cr.input_ds ~ '.H', cr.weight_ds ~ '.H', cr.part_ds ~ '.H', cr.panel_ds ~ '.H', cr.reshape_ds ~ '.L'] %}
 {% for p in range(6,-1,-1) %}
 packed_split_{{ p }}:
 {% set n = 112-16*p %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds[p] }} {{ cr.qf_out0 }}.L {{ cr.patches }} LR11 {% if p % 2 == 0 %}; SET LR2 {{ cr.reshape_ds }} ; SET LR3 {{ cr.reshape_ds }}{% endif %} {% if n in [112,96] %}; SET LR1 CR0{% endif %} ;;
 {% if p % 2 == 0 %}
 SUB LR2 LR2 {{ cr.reshape_ds }}.L ; SUB LR3 LR3 {{ cr.reshape_ds }}.L {% if n == 112 %}; INC LR1 2{% endif %} ;;
 INC LR2 1 ; INC LR3 1 {% if n >= 48 %}; {{ zero_mul() }} ; ACC.STRIDE 16 on {{ 'on' if n == 48 else 'off' }} LR0{% endif %} ;;
 ADDBI LRD2 4 ; SET LR5 LR2 {% if n == 112 %}; {{ zero_mul() }} ; ACC.STRIDE 16 on on LR1{% endif %} ;;
 SET LR2 LR5 ;;
 {{ zero_mul() }} ; ACC.RESHAPE LRD2 LRD2 0 ; ADDBI LRD2 {{ n-16 }} ;;
 {{ zero_mul() }} ; ACC.RESHAPE LRD2 LRD2 0 ; ADDBI LRD2 8 ;;
 {% else %}
 {{ zero_mul() }} ; ACC.STRIDE 16 on {{ 'on' if n == 32 else 'off' }} LR0 {% if n == 96 %}; INC LR1 2 ;; {{ zero_mul() }} ; ACC.STRIDE 16 on on LR1{% endif %} ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.patches }} LR1 ; ADD LR1 LR11 CR1 ; INC LR11 2 ; BLT.S LR8 LR15 packed_channel ;;
 {% if p > 0 %}B packed_stored ;;{% endif %}
 {% endfor %}
 packed_stored:

 {# Finish the original row with the right-hand part of this tile and
    the left-hand part of the preceding tile. They were scaled separately. #}
 SET LR8 LR11 ; SET LR13 LR11 ; SET LR9 LR14 ;;
 {% for i in range((2*cout+254)//255) %}
 DEC LR8 {{ [255,2*cout-255*i]|min }} ;;
 {% endfor %}
 SET LR10 LR8 ; SET LR5 LR4 ; SET LR1 CR0 ;;
 SUB LR5 LR5 LR6 ; INC LR1 16 ; SET LR3 LR4 ;;
 INC LR5 16 ; INC LR3 128 ; SET LR1 CR0 ;;
 INC LR1 255 ;;
 INC LR1 129 ;;
 LD.MULT.CYCLIC LR1 {{ cr.patches }} LR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.patches }} LR12 ;;
 SET LR2 LR5 ;;
 INC LR2 255 ;;
 INC LR2 1 ; LD.MULT R0 LR0 {{ cr.masks }} ;;
 INC LR1 1 ; SET LR7 CR0 ;;
 INC LR7 16 ;;
 BEQ LR6 LR7 packed_unpack_first ;;
 SET LR10 LR1 ; BNE LR8 LR1 packed_prev_ready ;;
 {% for i in range((2*cout+254)//255) %}
 INC LR10 {{ [255,2*cout-255*i]|min }} ;;
 {% endfor %}
 packed_prev_ready:
 DEC LR10 1 ; SUB LR9 LR9 {{ tiles }} ; SET LR7 LR13 ;;
 LD.MULT.CYCLIC LR8 {{ cr.patches }} LR4 ; DEC LR7 2 ;;
 packed_unpack_pair:
 MULT.RC.VE LR5 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR10 2 ; LD.MULT.CYCLIC LR10 {{ cr.patches }} LR3 ; ADD LR9 LR9 {{ tiles }} ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.MAX ;;
 MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR8 2 ; LD.MULT.CYCLIC LR8 {{ cr.patches }} LR4 ; BLT.S LR8 LR7 packed_unpack_pair ;;
 B packed_next ;;
 packed_unpack_first:
 SUB LR9 LR9 {{ tiles }} ;;
 packed_first_channel:
 LD.MULT.CYCLIC LR8 {{ cr.patches }} LR4 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR8 2 ; ADD LR9 LR9 {{ tiles }} ;;
 MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; BLT.S LR8 LR13 packed_first_channel ;;
 packed_next:
 SET LR11 LR1 ;;
 {# If the finished buffer ends at the second buffer's start, use that
    second buffer next; otherwise wrap to the first. #}
 {% for i in range((2*cout+254)//255) %}INC LR1 {{ [255,2*cout-255*i]|min }} ;;
 {% endfor %}
 BNE LR13 LR1 packed_advance ;;
 SET LR11 LR13 ;;
 packed_advance:
 SET LR1 CR0 ; SET LR7 CR0 ; INC LR14 1 ;;
 INC LR1 112 ; INC LR7 11 ;;
 BEQ LR6 LR1 packed_unpack_last ; INC LR6 16 ; SET LR1 CR0 ;;
 INC LR1 32 ;;
 {% for p in range(5) %}
 BEQ LR6 LR1 packed_tile ;;
 INC LR7 1 ; INC LR1 16 ;;
 {% endfor %}
 B packed_tile ;;
 packed_unpack_last:
 SET LR8 LR13 ; SET LR9 LR14 ; SET LR2 LR3 ;;
 INC LR2 16 ;;
 {% for i in range((2*cout+254)//255) %}
 DEC LR8 {{ [255,2*cout-255*i]|min }} ;;
 {% endfor %}
 INC LR8 1 ;;
 SUB LR9 LR9 {{ tiles }} ;;
 packed_last_channel:
 LD.MULT.CYCLIC LR8 {{ cr.patches }} LR3 ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR8 2 ; ADD LR9 LR9 {{ tiles }} ;;
 MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; BLT.S LR8 LR13 packed_last_channel ;;
 INC LR14 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR6 16 ; INC LR7 10 ; BLT.S LR14 {{ tiles }} packed_tile ;;
 HALT ;;
{% endmacro %}
{% endif %}

{% if direct %}
 {% if wide_pack %}
 {# PC 1..7 are indexed by (output_y + 1) mod 8 at the final tap. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; B direct_init ;;
 {% for p in range(7) %}B packed_split_{{ p }} ;;
 {% endfor %}
 {% endif %}
{# Pad only vertically. Three horizontal taps consume each loaded row,
   with both coefficient components resident in R0/R1. #}
 {% macro direct_taps(p, repeat, more, fast) %}
 {% for k in range(9) %}
 {% set x = k % 3 %}
 {% set ix = ['LR3','LR4','LR5'][x] %}
 {% set shift = ['LR2','LR0','LR1'][x] %}
   {% set single = fast and in0_d3 > 64 %}
   {# Five panels, with an even-indexed tail, permit alternating R0/R1
      while keeping the partial-panel bound in LR13 unchanged. #}
   {% set opt = single and cin == 64 and in0_d3 == 112 %}
   {# Wide E2 panels use one component; wide E1 keeps residuals for the
      two off-center horizontal taps on the middle row. Match fold(). #}
   {% set skip = single or (in0_d3 > 64 and k not in [3,5]) or (fast and k in [0,1,6,7]) %}
 MULT.RC.VE {{ ix }} {{ 'LR10' if opt and p % 2 else 'LR9' }} 0 {{ shift }} {{ full }} {{ qi }} ; ACC.ADD ; INC {{ 'LR10' if opt and p % 2 else 'LR9' }} 1 {% if opt and p > 0 and k == 0 %}; SET {{ 'LR9 LR1' if p % 2 else 'LR10 LR3' }}{% endif %} {% if skip and not single %}; INC LR10 1{% endif %} {% if k == 7 and more and opt %}; INC LR8 2 ; {{ 'DEC' if p % 2 else 'INC' }} LR12 128 ; LD.MULT {{ 'R1' if p % 2 == 0 else 'R0' }} LR8 {{ cr.weights }}{% endif %} {% if k == 8 and more and not skip %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }}{% endif %} {% if not skip or x != 2 %};;{% endif %}
 {% if not skip %}MULT.RC.VE {{ ix }} LR10 0 {{ shift }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1{% endif %}
 {% if x == 2 %}
 {% if k < 8 or repeat or more %}; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 ; INC LR7 1{% endif %}
  {% if k == 8 and repeat %}; BLT.S {{ 'LR10' if opt and p % 2 else 'LR9' }} LR{{ 12 if (p+1)*14 <= cin else 13 }} direct_panel_{{ p }}_{{ 'fast' if fast else 'full' }}{% endif %}
  {% if k == 8 and not repeat and not more %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if single %}; INC LR8 1{% endif %}; BLT.S LR8 {{ 'LR15' if fast else weight_rows }} direct_channel_{{ 'fast' if fast else 'full' }}{% endif %}
 {% endif %} {% if not skip or x == 2 %};;{% endif %}
 {# With no residual word, the patch prefetch and next R0 load cannot share a word. #}
  {% if skip and k == 8 and more and not opt %}INC LR8 {{ 2 if single else 1 }} ; LD.MULT R0 LR8 {{ cr.weights }} {% if single %}; SET LR9 LR1{% endif %} ;;{% endif %}
 {% endfor %}
{% endmacro %}
 {% macro direct_panel(p, count, more, fast) %}
 {% if not (fast and in0_d3 > 64) %}INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ; SET LR9 LR1 ; SET LR10 LR3 ;;{% endif %}
 {% if count > 1 %}
 direct_panel_{{ p }}_{{ 'fast' if fast else 'full' }}:
 {{ direct_taps(p, true, false, fast) }}
 {% endif %}
 {{ direct_taps(p, false, more, fast) }}
{% endmacro %}

{% macro gather_rows(tag, first, last, prefetch) %}
 {% for y in range(3) %}
 {% set zero = (first and y == 0) or (last and y == 2) %}
 {% set advance = (not last and y < 2 and not zero) or (last and y == 0 and not first) %}
 MULT.RC.VE LR4 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.patches }} LR14 ; INC LR14 1
 {% if advance %}; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR4{% endif %}
 {% if y == 2 and prefetch %}; ADD LR7 LR7 LR10 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR4 ; BLT.S LR7 LR15 gather_direct_{{ tag }}{% endif %} ;;
 {% endfor %}
{% endmacro %}

{% macro gather_direct(tag, first, last) %}
  SET LR7 LR6 ; SET LR14 LR1 ; ADD LR15 LR6 {{ input_rows }} ;;
 {% if not first %}DEC LR7 1 ;;{% endif %}
  LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR4 ; SET LR10 {{ tiles }} ; SUB LR15 LR15 {{ tiles }} ;;
 {% if cin > 1 %}
 {% if not (first and last) %}DEC LR10 {{ 1 if first or last else 2 }} ;;{% endif %}
 gather_direct_{{ tag }}:
 {{ gather_rows(tag, first, last, true) }}
 {% endif %}
 {{ gather_rows(tag, first, last, false) }}
 B direct_compute ;;
{% endmacro %}

 direct_init:
 {% if not wide_pack %}SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;{% endif %}
 DEC LR1 1 ; INC LR2 1 ; SET LR3 CR0 {% if wide_pack %}; BEQ {{ cr.qf_in0 }}.L {{ parts }} packed_init{% endif %} ;;
 INC LR3 127 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 INC LR4 128 ; INC LR5 129 ; SET LR6 CR0 ;;
 SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR12 115 ; INC LR13 {{ 9 * (cin % 14 or 14) - 11 if (cin % 14 or 14) > 1 else 0 }} ;;
 {% if in0_d2 == 1 %}
 direct_tile:
 {{ gather_direct('single', true, true) }}
 {% else %}
 {# First and last tiles omit the out-of-image row loads. #}
 B direct_top ;;
 direct_tile:
  BEQ LR6 {{ panels }} direct_bottom ;;
 {{ gather_direct('middle', false, false) }}
 direct_top:
 {{ gather_direct('top', true, false) }}
 direct_bottom:
 {{ gather_direct('bottom', false, true) }}
 {% endif %}
 direct_compute:
 SET LR8 LR1 ; SUB LR11 LR6 {{ tiles }} {% if not wide_pack %}; BEQ {{ cr.qf_in0 }}.L {{ parts }} direct_fast{% endif %} ;;
 {% for fast in ([false] if wide_pack else [false,true]) %}
 {% if fast %}direct_fast:
 SET LR8 {{ weight_rows }} ; SET LR15 {{ weight_rows }} ;;
 ADD LR15 LR15 {{ weight_rows }} ;;
 {% if in0_d3 <= 64 %}INC LR15 1 ;;{% endif %}
 {% endif %}
 direct_channel_{{ 'fast' if fast else 'full' }}:
 INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR4 ; SET LR7 LR0 ; ADD LR11 LR11 {{ tiles }} ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR4 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ;;
 {# Prime the spatial pipeline once; the last tap of each channel loads
    the next channel's first row, including across panel boundaries. #}
  LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 {% if fast and in0_d3 > 64 %}; SET LR9 LR1 {% if cin == 64 and in0_d3 == 112 %}; SET LR10 LR3{% endif %}{% endif %} ;;
 {% for p in range((cin + 13) // 14) %}
 {{ direct_panel(p, [14, cin - p * 14]|min, (p+1)*14 < cin, fast) }}
 {% endfor %}
 INC LR6 1 ; BLT.S LR6 {{ panels }} direct_tile ;;
 HALT ;;
 {% endfor %}
 {% if wide_pack %}{{ packed_path() }}{% endif %}

{% else %}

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
 SET LR15 LR11 {% if dense %}; INC LR1 1{% endif %} ; LD.MULT R0 LR10 {{ cr.masks }} ;;
 {% if delta < 0 %}DEC LR15 {{ -delta }} ;;{% elif delta > 0 %}INC LR15 {{ delta }} ;;{% endif %}
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR10 1 ;;
 {% if not dense %}INC LR1 1 ;;{% endif %}
{% endmacro %}

{% macro packed_group(ky, spill) %}
 {% set delta = ky * (128-(pack-1)*in0_d3 if spill else in0_d3) %}
 {% set residual = delta % 16 %}
 {% set prep = 0 if residual <= 2 or residual >= 14 else (residual-2 if residual <= 8 else residual-14) %}
 {% set tag = (ky+1)|string ~ ('s' if spill else 'l') %}
 SET LR9 LR4 ; SET LR8 LR5 ;;
 {% if spill %}
 {% if ky < 0 %}DEC LR9 1 ; DEC LR8 1 ;;{% else %}INC LR9 1 ; INC LR8 1 ;;{% endif %}
 {{ 'BLT.S LR8 CR0' if ky < 0 else 'BGE.S LR8 ' ~ tiles }} packed_zero_{{ tag }} ;;
 {% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR11 ;;
 {% if delta != 0 %}LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ 'LR0' if delta < 0 else 'LR12' }} ;;{% endif %}
 {% if spill %}B packed_ready_{{ tag }} ;;
 packed_zero_{{ tag }}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR11 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} {{ 'LR0' if delta < 0 else 'LR12' }} ;;
 packed_ready_{{ tag }}:
 {% endif %}
 {% if prep != 0 and (prep < 0) != (delta < 0) %}
 {% if spill %}
 {{ 'BLT.S LR8 CR0' if ky < 0 else 'BGE.S LR8 ' ~ tiles }} packed_other_zero_{{ tag }} ;;
 {% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ 'LR0' if prep < 0 else 'LR12' }} ;;
 {% if spill %}B packed_other_ready_{{ tag }} ;;
 packed_other_zero_{{ tag }}:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} {{ 'LR0' if prep < 0 else 'LR12' }} ;;
 packed_other_ready_{{ tag }}:
 {% endif %}
 {% endif %}
 {% for step in range(((prep|abs)+2)//3) %}
 {% set d = [3, (prep|abs)-3*step]|min * (1 if prep > 0 else -1) %}
 {% set side = 'LR0' if d < 0 else 'LR12' %}
 SET LR15 LR11 ;;
 {{ 'DEC' if d < 0 else 'INC' }} LR15 {{ d|abs }} ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.patches }} LR11 ;;
 LD.MULT.CYCLIC LR1 {{ cr.patches }} {{ side }} ;;
 {% if loop.last and (d < 0) != (delta < 0) %}LD.MULT.CYCLIC LR1 {{ cr.patches }} {{ 'LR0' if delta < 0 else 'LR12' }} ;;{% endif %}
 {% endfor %}
 {% for x in [-1,0,1] %}{{ sample(delta-prep+x) }}{% endfor %}
{% endmacro %}

{% macro patches(ky) %}
 {% if pack > 1 and not dense %}
 {{ packed_group(ky, false) }}
 {% if ky != 0 %}{{ packed_group(ky, true) }}{% endif %}
 {% else %}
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
 {% endif %}
{% endmacro %}

{# Each panel is stored as two residual components. Rewind the patch
   pointer between components, never rounding the accumulated output. #}
{% macro panel(n, tag) %}
 {% if pack > 1 and not dense %}
 SET LR7 LR0 ; SET LR14 LR11 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
 INC LR5 1 ; DEC LR7 1 ; DEC LR14 1 ; LD.MULT R1 LR5 {{ cr.weights }} ;;
 INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 ;;
 {% if n > 1 %}
 paired_{{ tag }}:
 MULT.RC.VE LR11 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
 MULT.RC.VE LR11 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR14 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 ; BLT.S LR7 {{ 'LR8' if n == 128 else 'LR9' }} paired_{{ tag }} ;;
 {% endif %}
 MULT.RC.VE LR11 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
 MULT.RC.VE LR11 LR14 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR14 1 ; INC LR4 1 ;;
 {% else %}
 {% if not dense %}SET LR10 LR4 ; SET LR14 CR0 ;;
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
 BLT.S LR14 {{ parts }} part_{{ tag }} ;;{% endif %}
 {% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 128 ; INC LR12 255 ;;
 INC LR12 1 ;;
 tile:
 SET LR1 CR0 ; SET LR4 LR5 ; ADD LR14 LR5 {{ input_rows }} ;;
 {% if dense %}DEC LR1 1 ;;{% endif %}
 gather:
 SET LR10 CR0 ;;
 INC LR10 1 ;;
 {% if chunks == 2 %}
 BEQ LR13 CR0 mask_start ;;
 INC LR10 15 ;;
 mask_start:
 {% endif %}
 {% if dense %}SET LR9 LR4 ;;{{ neighbors('narrow') }}{% endif %}
 {% for ky in [-1,0,1] %}{{ patches(ky) }}{% endfor %}
 ADD LR4 LR4 {{ tiles }} ;;
 BLT.S LR4 LR14 gather ;;

 {% if pack > 1 and not dense %}
 {# Local and spill masks select disjoint lanes. Compact the gathered
    fifteen tap rows into nine before reusing them for each channel. #}
 SET LR4 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
 compact:
 {% for ky in range(3) %}
 {% for x in range(3) %}
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR11 {% if ky != 1 %}; SET LR7 LR4{% endif %} ;;
 {% if ky != 1 %}
 INC LR7 3 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR11 ; INC LR4 1 ;;
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ;;
 {% else %}
 MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR1 ; INC LR4 1 ;;
 {% endif %}
 INC LR1 1 ;;
 {% endfor %}
 {% if ky != 1 %}INC LR4 3 ;;{% endif %}
 {% endfor %}
 INC LR14 1 ; BLT.S LR14 {{ parts }} compact ;;
 {% endif %}

 SET LR2 LR5 ; SET LR5 CR0 ; SET LR6 LR3 ;;
 SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR8 {{ 126 if pack > 1 and not dense else 125 }} ;;
 {% set tail = ntaps % 128 %}
 {% set bound = tail - (2 if pack > 1 and not dense else 3) %}
 {% if bound > 0 %}INC LR9 {{ bound }} ;;{% elif bound == -1 %}DEC LR9 1 ;;{% endif %}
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
 BLT.S LR1 {{ panels }} panels ;;
 {% endif %}
 {% if tail %}{{ panel(tail, 'tail') }}{% endif %}
 {% if chunks == 2 %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 {% if chunks == 2 %}
 B stored ;;
 store_full:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 stored:
 {% endif %}
 ADD LR6 LR6 {{ tiles }} ;;
 BLT.S LR5 {{ weight_rows }} channel ;;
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
 BLT.S LR5 {{ tiles }} tile ;;
 HALT ;;
{% endif %}
