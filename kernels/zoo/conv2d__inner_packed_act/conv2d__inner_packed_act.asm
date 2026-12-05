{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 and in0_d3 % 16 == 0 %}
{% set ntaps = (15 if not dense and chunks == 2 else 9) * cin %}
{% set direct = pack == 1 and chunks == 1 and cin <= 126 %}

{% if dense and pack == 2 and in0_d2 > pack and cin % 4 == 0 %}
{# Stream three packed rows per input channel. A ±64 vertical shift
   reads across two adjacent slots, and the DS cuts each 64-pixel edge.
   Retire slots in tap order so the next channel is ready without stalls. #}
{% set slot = ['LR0', 'LR3', 'LR4', 'LR5'] %}
{% macro stream_taps(tag, phase, end_panel, final) %}
{% set curr = (1 - phase) % 4 %}
{% for k in range(9) %}
MULT.RC.VE LR6 LR7 0 {{ ['LR1','LR0','LR2'][k % 3] }} {{ cr.tail }}.L {{ qi }} ; ACC.ADD
; {% if k == 0 %}INC.MODP2 LR6 LR14 9{% else %}INC LR6 {{ 62 if k % 3 == 0 else 1 }}{% endif %} ; INC LR7 1
{% if k == 1 %}; LD.MULT.CYCLIC {{ 'LR0' if tag == 'bottom' else 'LR8' }} {{ cr.masks if tag == 'bottom' else cr.in0 }} {{ slot[(curr+1)%4] }}{% endif %}
{% if not final %}
{% if k == 0 %}; DEC LR13 1{% endif %}
{% if k == 2 %}
{% if tag == 'top' %}; LD.MULT.CYCLIC LR0 {{ cr.masks }} {{ slot[(curr+2)%4] }}
{% else %}; ADD LR8 LR8 {{ cr.panels if tag == 'bottom' else cr.input_rows }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} {{ slot[(curr+2)%4] }}{% endif %}
{% elif k == 4 %}
{% if tag == 'top' %}; ADD LR8 LR8 {{ cr.panels }}{% else %}; INC LR8 1{% endif %}
; LD.MULT.CYCLIC LR8 {{ cr.in0 }} {{ slot[(curr-1)%4] }}
{% elif k == 8 %}
{% if tag != 'bottom' %}; INC LR8 1{% endif %}
{% if phase == 2 %}; BEQ LR13 CR0 stream_last_{{ tag }}{% elif end_panel %}; B stream_panel_{{ tag }}{% endif %}
{% endif %}
{% elif k == 8 %}
; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; BLT.S LR9 {{ cr.weight_rows }} stream_channel_{{ tag }}
{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro stream_tile(tag) %}
stream_{{ tag }}:
SET LR9 LR2 ; SUB LR10 LR11 {{ cr.tiles }} ;;
stream_channel_{{ tag }}:
INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR5 ; SET LR8 LR11 ; SET LR13 {{ cr.parts }} ;;
MULT.RC.VE LR5 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR5 {% if tag != 'top' %}; DEC LR8 1{% endif %} ;;
MULT.RC.VE LR5 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC {{ 'LR0' if tag == 'top' else 'LR8' }} {{ cr.masks if tag == 'top' else cr.in0 }} LR0 ; SET LR6 LR15 ; ADD LR10 LR10 {{ cr.tiles }} ;;
{% if tag != 'top' %}INC LR8 1 ;{% endif %} LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR3 ;;
{% if tag == 'bottom' %}LD.MULT.CYCLIC LR0 {{ cr.masks }} LR4{% else %}INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR4{% endif %} ;;
stream_panel_{{ tag }}:
INC LR9 1 ; LD.MULT R0 LR9 {{ cr.weights }} ; SET LR7 LR2 ;;
{% for p in range(12) %}{{ stream_taps(tag, p % 4, p == 11, false) }}{% endfor %}
stream_last_{{ tag }}:
{{ stream_taps(tag, 3, false, true) }}
{% if tag != 'bottom' %}INC LR11 1 ; B stream_dispatch ;;{% else %}HALT ;;{% endif %}
{% endmacro %}

SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
DEC LR2 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
INC LR3 128 ; INC LR4 255 ; SET LR5 CR0 ;;
INC LR4 1 ; INC LR5 192 ; SET LR11 CR0 ;;
INC LR5 192 ; INC LR1 1 ; SET LR14 CR0 ;;
INC LR14 254 ; SET LR15 LR4 ;;
INC LR15 65 ; B stream_top ;;
stream_dispatch:
BEQ LR11 {{ cr.panels }} stream_bottom ;;
{{ stream_tile('middle') }}
{{ stream_tile('top') }}
{{ stream_tile('bottom') }}

{% elif direct %}
{# Pad only vertically. Three horizontal taps consume each loaded row,
   with both coefficient components resident in R0/R1. #}
 {% macro direct_taps(p, repeat, more, fast) %}
 {% for k in range(9) %}
 {% set x = k % 3 %}
 {% set ix = ['LR3','LR4','LR5'][x] %}
 {% set shift = ['LR2','LR0','LR1'][x] %}
 MULT.RC.VE {{ ix }} LR9 0 {{ shift }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 {% if fast and k in [0,6] %}; INC LR10 1{% endif %} {% if k == 8 and more %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }}{% endif %} ;;
 {% if not fast or k not in [0,6] %}MULT.RC.VE {{ ix }} LR10 0 {{ shift }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1{% endif %}
 {% if x == 2 %}
 {% if k < 8 or repeat or more %}; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 ; INC LR7 1{% endif %}
 {% if k == 8 and repeat %}; BLT.S LR9 LR{{ 12 if (p+1)*14 <= cin else 13 }} direct_panel_{{ p }}_{{ 'fast' if fast else 'full' }}{% endif %}
 {% if k == 8 and not repeat and not more %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; BLT.S LR8 {{ 'LR15' if fast else cr.weight_rows }} direct_channel_{{ 'fast' if fast else 'full' }}{% endif %}
 {% endif %} {% if not fast or k not in [0,6] %};;{% endif %}
 {% endfor %}
{% endmacro %}
 {% macro direct_panel(p, count, more, fast) %}
 INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ; SET LR9 LR1 ; SET LR10 LR3 ;;
 {% if count > 1 %}
 direct_panel_{{ p }}_{{ 'fast' if fast else 'full' }}:
 {{ direct_taps(p, true, false, fast) }}
 {% endif %}
 {{ direct_taps(p, false, more, fast) }}
{% endmacro %}

{% macro gather_direct(tag, first, last) %}
 SET LR7 LR6 ; SET LR14 LR1 ; ADD LR15 LR6 {{ cr.input_rows }} ;;
 SET LR10 {{ cr.tiles }} {% if not first %}; DEC LR7 1{% endif %} ;;
 {% if not (first and last) %}DEC LR10 {{ 1 if first or last else 2 }} ;;{% endif %}
 gather_direct_{{ tag }}:
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR4 ;;
 {% for y in range(3) %}
 {% set zero = (first and y == 0) or (last and y == 2) %}
 {% set advance = (not last and y < 2 and not zero) or (last and y == 0 and not first) %}
 MULT.RC.VE LR4 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR14 ; INC LR14 1
 {% if advance %}; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR4{% endif %}
 {% if y == 2 %}; ADD LR7 LR7 LR10 ; BLT.S LR7 LR15 gather_direct_{{ tag }}{% endif %} ;;
 {% endfor %}
 B direct_compute ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR1 1 ; INC LR2 1 ; SET LR3 CR0 ;;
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
 BEQ LR6 {{ cr.panels }} direct_bottom ;;
 {{ gather_direct('middle', false, false) }}
 direct_top:
 {{ gather_direct('top', true, false) }}
 direct_bottom:
 {{ gather_direct('bottom', false, true) }}
 {% endif %}
 direct_compute:
 SET LR8 LR1 ; SUB LR11 LR6 {{ cr.tiles }} ; BEQ {{ cr.qf_in0 }}.L {{ cr.parts }} direct_fast ;;
 {% for fast in [false, true] %}
 {% if fast %}direct_fast:
 SET LR8 {{ cr.weight_rows }} ; SET LR15 {{ cr.weight_rows }} ;;
 ADD LR15 LR15 {{ cr.weight_rows }} ;;
 INC LR15 1 ;;
 {% endif %}
 direct_channel_{{ 'fast' if fast else 'full' }}:
 INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR4 ; SET LR7 LR0 ; ADD LR11 LR11 {{ cr.tiles }} ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR4 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ;;
 {# Prime the spatial pipeline once; the last tap of each channel loads
    the next channel's first row, including across panel boundaries. #}
 LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 ;;
 {% for p in range((cin + 13) // 14) %}
 {{ direct_panel(p, [14, cin - p * 14]|min, (p+1)*14 < cin, fast) }}
 {% endfor %}
 INC LR6 1 ; BLT.S LR6 {{ cr.panels }} direct_tile ;;
 HALT ;;
 {% endfor %}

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

{% macro packed_group(ky, spill) %}
 {% set delta = ky * (128-(pack-1)*in0_d3 if spill else in0_d3) %}
 {% set residual = delta % 16 %}
 {% set prep = 0 if residual <= 2 or residual >= 14 else (residual-2 if residual <= 8 else residual-14) %}
 {% set tag = (ky+1)|string ~ ('s' if spill else 'l') %}
 SET LR9 LR4 ; SET LR8 LR5 ;;
 {% if spill %}
 {% if ky < 0 %}DEC LR9 1 ; DEC LR8 1 ;;{% else %}INC LR9 1 ; INC LR8 1 ;;{% endif %}
 {{ 'BLT.S LR8 CR0' if ky < 0 else 'BGE.S LR8 ' ~ cr.tiles }} packed_zero_{{ tag }} ;;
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
 {{ 'BLT.S LR8 CR0' if ky < 0 else 'BGE.S LR8 ' ~ cr.tiles }} packed_other_zero_{{ tag }} ;;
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
 BLT.S LR14 {{ cr.parts }} part_{{ tag }} ;;{% endif %}
 {% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 128 ; INC LR12 255 ;;
 INC LR12 1 ;;
 tile:
 SET LR1 CR0 ; SET LR4 LR5 ; ADD LR14 LR5 {{ cr.input_rows }} ;;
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
 ADD LR4 LR4 {{ cr.tiles }} ;;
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
 INC LR14 1 ; BLT.S LR14 {{ cr.parts }} compact ;;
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
 BLT.S LR1 {{ cr.panels }} panels ;;
 {% endif %}
 {% if tail %}{{ panel(tail, 'tail') }}{% endif %}
 {% if chunks == 2 %}
 BEQ LR13 CR0 store_full ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 {% if chunks == 2 %}
 B stored ;;
 store_full:
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 stored:
 {% endif %}
 ADD LR6 LR6 {{ cr.tiles }} ;;
 BLT.S LR5 {{ cr.weight_rows }} channel ;;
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
 HALT ;;
{% endif %}
