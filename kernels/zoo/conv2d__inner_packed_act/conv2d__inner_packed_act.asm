{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3]|max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% set dense = pack > 1 and pack * in0_d3 == 128 and in0_d3 % 16 == 0 %}
{% set ntaps = (15 if not dense and chunks == 2 else 9) * cin %}
{% set direct = pack == 1 and chunks == 1 and cin <= 126 %}

 {% if direct %}
 {% set single = cout <= 32 %}
 {% if single %}
 {# A four-row ring holds clean horizontal tails and vertical zero padding.
    Stage each scanline once, then reuse it across three output scanlines. #}
 {% set panel = 14 %}
 {% set group = 3 %}
 {% set modulo = 2 + ([1,2,4,8,16,32,64] | select('lt', cin) | list | length) %}
 {% macro stream() %}
     SET LR8 LR1 ; SUB LR11 LR6 {{ cr.tiles }} ;;
     SET LR10 {{ cr.tail }}.H ; SET LR14 {{ cr.full }}.H ;;
 single_channel:
     INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ; ADD LR11 LR11 {{ cr.tiles }} ;
     SET LR7 LR15 ;;
     MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ;;
     MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ;;
     LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 ;;
     {% macro taps(p, repeat, more, pair_head=false, correct=true) %}
     {% for k in range(9) %}
     {% set x = k % 3 %}
     {% set next_row = x == 2 and (k != 8 or repeat or more or pair_head) %}
     {% if k == 4 and correct %}
     MULT.RC.VE {{ ['LR3', 'LR4', 'LR5'][x] }} LR2 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR2 1 ;;
     {% endif %}
     MULT.RC.VE {{ ['LR3', 'LR4', 'LR5'][x] }} LR9 0 {{ ['LR0', 'LR0', 'LR1'][x] }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1
     {% if x == 1 and k != 7 %}; INC.MODP2 LR7 LR10 {{ modulo }}{% endif %}
     {% if k == 6 and (repeat or more or pair_head) %}; INC LR7 1{% endif %}
     {% if k == 7 and (repeat or more or pair_head) %}; INC.MODP2 LR7 LR14 {{ modulo }}{% endif %}
     {% if k == 8 and more %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }}{% elif next_row %}; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4{% endif %}
     {% if k == 8 and repeat %}; BLT.S LR9 LR{{ 12 if (p+1)*panel <= cin else 13 }} single_panel_{{p}}{% endif %}
     {% if k == 8 and not repeat and not more and not pair_head %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; BLT.S LR8 {{ cr.weight_rows }} single_channel{% endif %} ;;
     {% if k == 8 and more %}LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 ;;{% endif %}
     {% endfor %}
     {% endmacro %}
     {% for p in range((cin + panel - 1) // panel) %}
     {% set count = [panel, cin - p * panel] | min %}
     INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ; SET LR9 LR1 ; SET LR2 LR3 ;;
     {% set groups = count // group %}
     {% set rem = count % group %}
     {% if groups > 1 %}
 single_panel_{{p}}:
     {% for c in range(group - 1) %}{{ taps(p, false, false, true, c == 0) }}{% endfor %}
     {{ taps(p, true, false, false, false) }}
     {% endif %}
     {% for c in range(count if groups == 0 else group + rem) %}
     {{ taps(p, false, (p+1)*panel < cin and loop.last, not loop.last, c % group == 0) }}
     {% endfor %}
     {% endfor %}
 {% endmacro %}

 {% macro stage(tag, zero) %}
     SET LR7 LR15 ; SET LR10 CR0 ; SET LR14 {{ cr.full }}.H ;;
     INC.MODP2 LR7 LR14 {{ modulo }} ;;
     DEC LR7 1 ;;
     {% if not zero %}
     SET LR14 LR6 ;;
     INC LR14 1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR4 ;;
     {% endif %}
     {% if cin > 1 %}
 stage_{{ tag }}:
     MULT.RC.VE LR4 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;
     ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR7 ; INC LR7 1 ; INC LR10 1
     {% if not zero %}; ADD LR14 LR14 {{ cr.tiles }} ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR4{% endif %}
     ; BLT.S LR10 {{ cr.input_rows }} stage_{{ tag }} ;;
     {% endif %}
     MULT.RC.VE LR4 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ qi }} {{ cr.patches }} LR7 ; INC LR7 1 ;;
 {% endmacro %}

     SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
     DEC LR1 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
     INC LR3 127 ; INC LR4 128 ; SET LR5 CR0 ;;
     INC LR5 129 ; SET LR6 CR0 ; SET LR12 CR0 ;;
     INC LR12 {{ 9 * ((panel // group - 1) * group) - 2 }} ; SET LR13 CR0 ;;
     {% if (cin % panel or panel) // group > 1 %}INC LR13 {{ 9 * (((cin % panel or panel) // group - 1) * group) - 2 }} ;;{% endif %}
     SET LR15 {{ cr.full }}.H ;;
     {{ stage('top_zero', true) }}
     LD.MULT.CYCLIC LR0 {{ cr.patches }} LR0 ;;
     SET LR10 {{ cr.tail }}.H ;;
     INC.MODP2 LR15 LR10 {{ modulo }} ; DEC LR6 1 ;;
     {{ stage('first', false) }}
     SET LR6 CR0 ; SET LR15 CR0 ;;
 single_tile:
     BEQ LR6 {{ cr.panels }} single_bottom ;;
     {{ stage('next', false) }}
     B single_compute ;;
 single_bottom:
     {{ stage('bottom_zero', true) }}
 single_compute:
     {{ stream() }}
     INC.MODP2 LR15 LR10 {{ modulo }} ; INC LR6 1 ; BLT.S LR6 {{ cr.panels }} single_tile ;;
     HALT ;;
 {% else %}
{# Pad only vertically. Three horizontal taps consume each loaded row,
   with both coefficient components resident in R0/R1. #}
 {% macro direct_taps(p, repeat, more, fast) %}
 {% for k in range(9) %}
 {% set x = k % 3 %}
 {% set ix = ['LR3','LR4','LR5'][x] %}
 {% set shift = ['LR2','LR0','LR1'][x] %}
  {% set residual = not fast or k in [2,4,5,8] %}
  MULT.RC.VE {{ ix }} LR9 0 {{ shift }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 {% if not residual %}; INC LR10 1{% endif %} {% if k == 8 and more %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }}{% endif %} ;;
  {% if residual %}MULT.RC.VE {{ ix }} LR10 0 {{ shift }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR10 1{% endif %}
 {% if x == 2 %}
  {% if k < 8 or repeat or more %}; LD.MULT.CYCLIC LR7 {{ cr.patches }} LR4 ; INC LR7 1{% endif %}
 {% if k == 8 and repeat %}; BLT.S LR9 LR{{ 12 if (p+1)*14 <= cin else 13 }} direct_panel_{{ p }}_{{ 'fast' if fast else 'full' }}{% endif %}
  {% if k == 8 and not repeat and not more %}; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; BLT.S LR8 {{ 'LR15' if fast else cr.weight_rows }} direct_channel_{{ 'fast' if fast else 'full' }}{% endif %}
  {% endif %} {% if residual %};;{% endif %}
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
 {% endif %}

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
