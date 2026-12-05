{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set width = cr.width ~ '.L' %}
{% set w = in0_d3 %}
{% set batched = w in [8, 16] and in0_d2 % 4 == 0 and tap_count % 2 == 0 and act_out0 | default('identity') == 'identity' %}
{% set center_slot = 'LR2' if w == 8 else 'LR13' %}
{% set index = 'LR5' if w == 8 else 'LR11' %}

{% if w >= 64 %}
{% macro stream_load(y, edge, step) %}
 {% set ptr,slot = [("LR4","LR0"),("LR6","LR15"),("LR5","LR14")][y] %}
  {% if (y == 0 and edge == 'top') or (y == 1 and edge == 'bottom') %}
 LD.MULT.CYCLIC LR0 {{cr.masks}} {{slot}}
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
  MULT.RC.VE LR7 LR8 0 {{['LR10','LR0','LR11'][i%3]}} {{width}} {{qi}} ; ACC.ADD
  {% if boundary and loop.last %}
  ; LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; INC LR8 1 ; BLT.S LR13 {{cr.stream_panels}}.L {{tag}}
  {% else %}
  {% if boundary and i == 7 %}; INC LR13 1{% endif %}
  {% if refill and loop.first %}{% if w == 128 %}; {{stream_load(2,edge,true)}}{% endif %}; DEC LR8 {{125-i}}
  {% else %}
  {% if prefetch and i%3 == 2 %}; {{stream_load(i//3,edge,true)}}{% endif %}
  ; INC LR8 {{i-prev if not loop.first else i+1}}
  {% endif %}
  {% endif %}
  {% if delta > 0 %}; INC LR7 {{delta}}{% elif delta < 0 %}; DEC LR7 {{delta | abs}}{% endif %}
  {% if loop.last and repeat %}; BLT.S LR8 {{limit}} {{tag}}{% endif %} ;;
 {% endfor %}
{% endmacro %}

{% macro stream_outputs(edge) %}
 {% set nfull = (in0_d1-1)//14 %}
 {% set ntail = in0_d1-nfull*14 %}
 LD.MULT R0 LR0 {{cr.weights}} ; SET LR3 CR0 ; SET LR12 CR1 ; SUB LR2 LR1 {{cr.tiles}} ;;
 stream_out_{{edge}}:
 SUB LR4 LR1 CR1 ; SUB LR5 LR1 {{cr.tiles}} ; ADD LR6 LR1 CR1 ;;
 MULT.EE LR9 {{'CR1' if bias else 'CR0'}} 0 LR0 {{width}} {{qi}} ; ACC.ADD.FIRST ; {{stream_load(1 if w == 128 and edge == 'top' else 0,edge,false)}} ; SET LR7 LR9 ; SET LR8 CR0 ; SET LR13 CR0 ;;
 {% if edge == 'middle' or w == 64 %}{{stream_load(1,edge,false)}} ; INC LR7 2 ; INC LR8 125 ;;
 {% else %}INC LR7 2 ; INC LR8 125 ;;{% endif %}
 {% if nfull %}
 stream_panel_{{edge}}:
 {% if w == 64 %}{{stream_load(2,edge,true)}} ;;{% endif %}
 {{stream_channel(edge,'',true,false,refill=true)}}
 stream_mac_{{edge}}:
 {{stream_channel(edge,'stream_mac_' ~ edge,true,true,limit=cr.full ~ '.L')}}
 {{stream_channel(edge,'stream_panel_' ~ edge,true,false,true)}}
 {% endif %}
 {% if w == 64 %}{{stream_load(2,edge,true)}} ;;{% endif %}
 {{stream_channel(edge,'',ntail > 1,false,refill=true)}}
 {% if ntail > 2 %}
 stream_tail_{{edge}}:
 {{stream_channel(edge,'stream_tail_' ~ edge,true,true,limit=cr.full ~ '.H')}}
 {% endif %}
 {% if ntail > 1 %}{{stream_channel(edge,'',false,false)}}{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{width}} {{qo}} {{cr.out0}} LR2 ; ADD LR2 LR2 {{cr.tiles}} ; INC LR12 1 ; LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; BLT.S LR12 {{cr.counts}}.L stream_out_{{edge}} ;;
{% endmacro %}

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
 BLT.S LR1 {{cr.last}}.L stream_tile ;;
 {{stream_outputs('bottom')}}
 HALT ;;
{% elif stride == 2 and w == 16 %}
{# Form each decimated 3x3 tap from two successive output rows. #}
{% macro stride_tap(y, x) %}
 {% set a = ['LR0', 'LR13', 'LR13'][y] %}
 {% set b = ['LR13', 'LR14', 'LR14'][y] %}
 {% set rowoff = [16, 0, 16][y] %}
 SET LR2 {{a}} ;;
 {% if rowoff %}INC LR2 {{rowoff}} ;;{% endif %}
 {% if x == 0 %}DEC LR2 1 ;;{% elif x == 2 %}INC LR2 1 ;;{% endif %}
 MULT.RC.VE LR2 CR1 0 {{'LR6' if x == 0 else 'LR0'}} {{width}} {{qi}} ; ACC.RESHAPE LRD8 LRD10 0 ;;
 ADDBI LRD10 8 ;;
 SET LR2 {{b}} ;;
 {% if rowoff %}INC LR2 {{rowoff}} ;;{% endif %}
 {% if x == 0 %}DEC LR2 1 ;;{% elif x == 2 %}INC LR2 1 ;;{% endif %}
 MULT.RC.VE LR2 CR1 0 {{'LR6' if x == 0 else 'LR0'}} {{width}} {{qi}} ; ACC.RESHAPE LRD8 LRD10 0 ;;
 ACTIVATE.QUANTIZE identity {{cr.full}}.H {{qi}} {{cr.patches}} LR15 ; INC LR15 1 ; ADDBI LRD10 -8 ;;
{% endmacro %}
{% macro stride_panel(count, label, limit) %}
 LD.MULT R0 LR5 {{cr.weights}} ; SET LR7 CR0 ; SET LR12 LR13 ;;
 LD.MULT R1 LR5 {{cr.weights}} ; INC LR5 1 ; DEC LR7 1 ; DEC LR12 1 ;;
 LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ; INC LR5 1 ;;
 {% if count > 1 %}
 stride_mac_{{label}}:
 MULT.RC.VE LR13 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
 MULT.RC.VE LR13 LR12 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ; BLT.S LR7 {{limit}} stride_mac_{{label}} ;;
 {% endif %}
 MULT.RC.VE LR13 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
 MULT.RC.VE LR13 LR12 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR12 1 ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 INC LR13 128 ; SET LR14 CR0 ;;
 INC LR14 255 ;;
 INC LR14 1 ;;
stride_tile:
 SET LR8 CR0 ;;
 INC LR8 3 ;;
 {% for n in range(8) %}ADD LR8 LR8 LR8 ;;{% endfor %}
 INC LR8 2 ;;
 {% for n in range(8) %}ADD LR8 LR8 LR8 ;;{% endfor %}
 INC LR8 1 ;;
 {% for n in range(8) %}ADD LR8 LR8 LR8 ;;{% endfor %}
 SET LR10 LR8 ; ADD LR8 LR8 LR8 ;;
 SET LR9 LR8 ; SET LR11 LR10 ; SET LR6 LR8 ;;
 SET LR7 LR10 ;;
 ADDBI LRD8 8 ; ADDBI LRD10 4 ;;
 SET LR8 LR6 ; SET LR10 LR7 ; SET LR6 CR1 ;;
 ADD LR4 LR1 LR1 ; SET LR7 CR0 ; SET LR15 CR0 ;;
 SUB LR3 LR4 CR1 ; ADD LR5 LR4 CR1 ; DEC LR15 1 ;;
stride_channel:
 BEQ LR1 CR0 stride_zero ;;
 LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ; B stride_prev_ready ;;
stride_zero:
 LD.MULT.CYCLIC LR0 {{cr.masks}} LR0 ;;
stride_prev_ready:
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR13 ;;
 LD.MULT.CYCLIC LR5 {{cr.in0}} LR14 ;;
 {% for y in range(3) %}{% for x in range(3) %}{{stride_tap(y,x)}}{% endfor %}{% endfor %}
 ADD LR3 LR3 {{cr.tiles}} ; ADD LR4 LR4 {{cr.tiles}} ; ADD LR5 LR5 {{cr.tiles}} ;;
 ADD LR3 LR3 {{cr.tiles}} ; ADD LR4 LR4 {{cr.tiles}} ; ADD LR5 LR5 {{cr.tiles}} ;;
 INC LR7 1 ;;
 BLT.S LR7 {{cr.in0_d1}} stride_channel ;;

 SET LR5 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR8 126 ; SET LR10 LR1 ;;
 {% set tail = tap_count % 128 %}
 {% if tail > 2 %}INC LR9 {{tail-2}} ;;{% endif %}
stride_output:
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR5 1 ;;
 {% if panels %}
stride_panels:
 {{stride_panel(128, 'full', 'LR8')}}
 INC LR6 1 ;;
 BLT.S LR6 {{cr.stream_panels}} stride_panels ;;
 {% endif %}
 {% if tail %}{{stride_panel(tail, 'tail', 'LR9')}}{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{qo}} {{cr.out0}} LR10 ;;
 ADD LR10 LR10 {{cr.tiles}} ; BLT.S LR5 {{cr.counts}} stride_output ;;
 INC LR1 1 ;;
 BLT.S LR1 {{cr.tiles}} stride_tile ;;
 HALT ;;
{% else %}

{% macro set_index(reg, slot, shift) %}
    SET {{ reg }} {{ slot }} ;;
{% if shift %}
    {{ 'INC' if shift > 0 else 'DEC' }} {{ reg }} {{ shift | abs }} ;;
{% endif %}
{% endmacro %}

{# The middle vertical tap uses the original packed row. The outer
   taps combine one half of that row with one half of its neighbor. #}
{% macro gather(ky, kx, half=0) %}
{% set tag = ky ~ '_' ~ kx ~ '_' ~ half %}
{% set delta = 96 if batched and not half else 0 %}
{% set mask_base = 10 if delta else 0 %}
{% set mask = (7 if ky == 0 else 1 if ky == 1 else 4) + kx + mask_base %}
{% set tile_reg = 'LR15' if half else 'LR3' %}
{% if batched %}
    SET LR7 LR8 ;;
{% if half %}    INC LR7 1 ;;{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ center_slot }} ;;
{% if ky != 1 %}
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last ~ '.L' }} center_{{ tag }} ;;
    {{ 'DEC' if ky == 0 else 'INC' }} LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ;;
{% endif %}
center_{{ tag }}:
{% endif %}
{% if w == 8 and ky != 1 %}
    SET LR4 CR0 ;;
    INC LR4 {{ 1 + kx + mask_base }} ;;
    LD.MULT R0 LR4 {{ cr.masks }} ;;
    {{ set_index(index, center_slot, kx - 1 - delta) }}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ADDBI LRD10 {{ delta + (8 if ky == 2 else 0) }} ; ADDBI LRD12 {{ delta + (8 if ky == 0 else 0) }} ;;
    MULT.RC.VV {{ index }} R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 0 ;;
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last ~ '.L' }} reset_{{ tag }} ;;
    {{ set_index(index, 'LR14', kx - 1 - delta) }}
    ADDBI LRD10 {{ 8 if ky == 0 else -8 }} ; ADDBI LRD12 {{ -8 if ky == 0 else 8 }} ;;
    MULT.RC.VV {{ index }} R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD12 0 ;;
reset_{{ tag }}:
    SET LR10 LR9 ; SET LR11 LR9 ;;
    ADDBI LRD10 4 ;;
    SET LR10 LR9 ; SET LR12 LR9 ; SET LR13 LR11 ;;
{% else %}
    SET LR4 CR0 ;;
    INC LR4 {{ mask }} ;;
    LD.MULT R0 LR4 {{ cr.masks }} ;;
    {{ set_index(index, center_slot, (ky - 1) * w + kx - 1 - delta) }}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if ky != 1 %}
    BEQ {{ tile_reg }} {{ 'CR0' if ky == 0 else cr.last ~ '.L' }} store_{{ tag }} ;;
    SET LR4 CR0 ;;
    INC LR4 {{ (4 if ky == 0 else 7) + kx + mask_base }} ;;
    LD.MULT R0 LR4 {{ cr.masks }} ;;
    {{ set_index('LR11', 'LR14', (1 - ky) * w + kx - 1 - delta) }}
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
{% endif %}
store_{{ tag }}:
    ACTIVATE.QUANTIZE identity {{ full if delta else width }} {{ qi }} {{ cr.patches }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

{# Two independent NX8 rows per tap. Windows cross the slot boundary
   so each half keeps its own quantization metadata. #}
{% macro pair_mac(index, next_a, next_b, branch='') %}
    MULT.RC.VE {{ index }} LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1{% if next_a %} ; LD.MULT.CYCLIC LR4 {{ cr.patches }} {{ next_a }} ; INC LR4 1{% endif %} ;;
    MULT.RC.VE {{ index }} LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1{% if next_b %} ; LD.MULT.CYCLIC LR4 {{ cr.patches }} {{ next_b }} ; INC LR4 1{% endif %} {{ branch }} ;;
{% endmacro %}

{% macro reduce_panel(count, tag, limit) %}
{% if batched %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR12 LR13 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR7 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR0 ; INC LR5 1 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR4 1 ;;
{% if count > 2 %}
mac_{{ tag }}:
    {{ pair_mac('LR11', 'LR14', 'LR2') }}
    {{ pair_mac('LR15', 'LR0', 'LR13', '; BLT.S LR7 ' ~ limit ~ ' mac_' ~ tag) }}
{% endif %}
    {{ pair_mac('LR11', 'LR14', 'LR2') }}
    {{ pair_mac('LR15', '', '') }}
{% else %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR12 LR13 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR7 1 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR5 1 ;;
{% if count > 1 %}
mac_{{ tag }}:
    MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; BLT.S LR7 {{ limit }} mac_{{ tag }} ;;
{% endif %}
    MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR13 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR14 ;;
    SET LR15 LR14 ;;
    INC LR15 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR15 ;;
tile:
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR8 LR3 ;;
{% if w == 8 %}
    {{ set_index('LR2', 'LR0', 128) }}
    SET LR10 LR9 ; SET LR11 LR9 ;;
    ADDBI LRD10 4 ;;
    SET LR10 LR9 ; SET LR12 LR9 ; SET LR13 LR11 ;;
{% endif %}
{% if batched %}
    SET LR15 LR3 ;;
    INC LR15 1 ;;
{% endif %}
channel:
{% if batched %}
{% for y in range(3) %}
{% for x in range(3) %}
    {{ gather(y, x) }}
    {{ gather(y, x, 1) }}
{% endfor %}
{% endfor %}
{% else %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} {{ center_slot }} ; SET LR7 LR8 ;;
    BEQ LR3 CR0 top ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ;;
top:
{% for x in range(3) %}{{ gather(0, x) }}{% endfor %}
{% for x in range(3) %}{{ gather(1, x) }}{% endfor %}
    BEQ LR3 {{ cr.last }}.L bottom ;;
    SET LR7 LR8 ;;
    INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR14 ;;
bottom:
{% for x in range(3) %}{{ gather(2, x) }}{% endfor %}
{% endif %}
    ADD LR8 LR8 {{ cr.tiles }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} channel ;;

{% set tail = tap_count % 128 %}
    SET LR5 CR0 ; SET LR8 CR0{% if w != 8 %} ; SET LR9 CR0{% endif %} ;;
{% if w == 8 %}    SET LR13 LR2 ;;{% endif %}
    SET LR10 LR3 ;;
    INC LR8 {{ 124 if batched else 126 }} ;;
{% if w != 8 and tail > (4 if batched else 2) %}    INC LR9 {{ tail - (4 if batched else 2) }} ;;{% endif %}
{% if batched %}
    {{ set_index('LR2', 'LR14', 128) }}
    {{ set_index('LR11', 'LR0', 96) }}
    {{ set_index('LR15', 'LR14', 96) }}
{% endif %}
output_channel:
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1{% if batched %} ; DEC LR4 1{% endif %} ;;
{% if panels %}
panel:
    {{ reduce_panel(128, 'full', 'LR8') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.stream_panels }} panel ;;
{% endif %}
{% if tail %}
{% if w == 8 %}
    SET LR6 CR0 ;;
{% if tail > (4 if batched else 2) %}    INC LR6 {{ tail - (4 if batched else 2) }} ;;{% endif %}
{% endif %}
    {{ reduce_panel(tail, 'tail', 'LR6' if w == 8 else 'LR9') }}
{% endif %}
{% if batched %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ qo }} {{ cr.out0 }} LR10 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 32 on on LR0 ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.patches }} LR1 ;;
    SET LR7 CR0 ;;
    INC LR7 32 ;;
    LD.MULT.CYCLIC LR1 {{ cr.patches }} LR0 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ qo }} {{ cr.out0 }} LR10 ;;
    DEC LR10 1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ qo }} {{ cr.out0 }} LR10 ;;
{% endif %}
    ADD LR10 LR10 {{ cr.tiles }} ;;
    BLT.S LR5 {{ cr.counts }} output_channel ;;
    INC LR3 {{ 2 if batched else 1 }} ;;
    BLT.S LR3 {{ cr.tiles }} tile ;;
    HALT ;;
{% endif %}
