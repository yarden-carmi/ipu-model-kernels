{# Stream a pair of coefficient digits, accumulating pixels in parallel. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.group_tail ~ '.L' %}
{% set pitch = (in0_d3 + 127) // 128 %}
{% set chunks = ((out0_d3 - 1) * stride + 128) // 128 %}
{% set blocks = (cin + 63) // 64 %}
{% macro step(r,n) %}
{% for k in range(0,n|abs,255) %}
{{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}

{% macro channels(tag,dx,n,advance) %}
SET LR11 CR0 ; SET LR12 LR13 ; LD.MULT R0 LR9 {{ cr.weights }} ;;
DEC LR12 65 ; INC LR9 1 ;;
{% if n != 64 %}SET LR8 LR0 ;;{{ step('LR8',n-1) }}{% endif %}
{% set end = 'CR15.L' if n == 64 else 'LR8' %}
{% if not dx and n > 1 %}
LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
{{ tag }}_pipe:
MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR10 LR10 {{ cr.plane }} ; INC LR12 1 ; BEQ LR11 {{ end }} {{ tag }}_final ;;
MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR11 1 ; B {{ tag }}_pipe ;;
{{ tag }}_final:
MULT.RC.VE LR0 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% else %}
{{ tag }}:
{% if dx %}
LD.MULT.CYCLIC LR15 {{ cr.in0 }} {{ 'LR0' if dx < 0 else 'LR13' }} ;;
{% endif %}
LD.MULT.CYCLIC LR10 {{ cr.in0 }} {{ 'LR13' if dx < 0 else 'LR0' }} ;;
MULT.RC.VE LR14 LR11 {{ [0,dx]|max }} LR7 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR10 LR10 {{ cr.plane }} ; INC LR12 1 {% if dx %}; ADD LR15 LR15 {{ cr.plane }}{% endif %} ;;
MULT.RC.VE LR14 LR12 {{ [0,dx]|max }} LR7 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; BLT.S LR11 {{ end }} {{ tag }} ;;
{% endif %}
{% if advance %}BLT.S LR9 LR8 {{ advance }} ;;
{% endif %}
{% endmacro %}

{% macro tap(y,x) %}
{% set tag = 'tap_' ~ y ~ '_' ~ x %}
{% set dx = x-padding %}
SET LR10 LR1 ; SET LR9 LR4 ; SET LR7 LR0 ;;
{{ step('LR10', y) }}
BLT.S LR10 LR0 {{ tag }}_end ;;
BGE.S LR10 {{ cr.size }}.L {{ tag }}_end ;;
ADD LR10 LR10 LR6 ;;
{% for i in range(pitch-1) %}ADD LR10 LR10 LR1 ;;{% endfor %}
{{ step('LR10', y*(pitch-1)) }}
{{ step('LR9', 2 + (y*kw+x)*blocks) }}
SET LR8 LR9 ; SET LR14 {{ 'LR13' if dx < 0 else 'LR0' }} ; SET LR15 LR10 ;;
{{ step('LR14', dx) }}
{% if dx < 0 %}
BEQ LR6 LR0 {{ tag }}_edge ;;
DEC LR15 1 ; B {{ tag }}_ready ;;
{% elif dx > 0 %}
SET LR11 {{ cr.widths }}.L ;;
DEC LR11 1 ;;
BGE.S LR6 LR11 {{ tag }}_edge ;;
INC LR15 1 ; B {{ tag }}_ready ;;
{% endif %}
{% if dx %}
{{ tag }}_edge:
{% if dx < 0 %}{{ step('LR7', -dx) }}{% else %}SET LR7 LR0 ;;{% endif %}
{{ tag }}_ready:
{% endif %}
{% if cin >= 64 %}
{{ step('LR8', cin // 64) }}
{{ tag }}_block:
{{ channels(tag ~ '_64',dx,64,tag ~ '_block' if cin >= 128 else '') }}
{% endif %}
{% if cin % 64 %}{{ channels(tag ~ '_tail',dx,cin % 64,'') }}{% endif %}
{{ tag }}_end:
{% endmacro %}

SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{{ step('LR1', -padding) }}
oy:
SET LR3 LR0 ; SET LR4 CR1 ; SET LR5 LR0 ;;
output_channel:
SET LR6 LR0 ; SET LR13 LR0 ;;
INC LR13 128 ;;
spatial_chunk:
SET LR11 {{ cr.widths }}.L ;;
DEC LR11 1 ;;
BLT.S LR6 LR11 mask_full ;;
SET LR11 CR1 ; B mask_load ;;
mask_full:
SET LR11 LR0 ;;
mask_load:
LD.MASK LR11 {{ cr.masks }} ;;
LD.MULT R0 LR4 {{ cr.weights }} ; ADD LR9 LR4 CR1 ;;
MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.weights }} ;;
MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% for y in range(kh) %}
{% for x in range(kw) %}
{{ tap(y,x) }}
{% endfor %}
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} CR15.H {{ cr.result }} LR5 ; INC LR6 1 ;;
LD.MULT R0 LR5 {{ cr.result }} ; SET LR8 LR5 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} CR15.H ; ACC.SUB ; INC LR8 {{ 4*chunks }} ;;
ACTIVATE.QUANTIZE identity {{ full }} CR15.H {{ cr.result }} LR8 ;;
INC LR5 1 ; BLT.S LR6 {{ cr.widths }}.H spatial_chunk ;;
ADD LR4 LR4 {{ cr.panel }} ; INC LR3 1 ; SET LR7 LR0 ;;
INC.MODP2 LR7 LR3 2 ;;
BEQ LR3 {{ cr.limits }}.H pack_group ;;
BNE LR7 LR0 output_channel ;;

{# Serialize the four spatial streams without mixing channels in input rows. #}
pack_group:
SET LR6 LR0 ; SET LR8 LR0 ; SET LR11 LR0 ;;
SET LR10 LR0 ; SET LR12 LR0 ; SET LR13 LR0 ;;
{{ step('LR10', stride) }}
{{ step('LR8', out0_d3-1) }}
INC LR12 127 ; SET LR15 LR0 ; DEC LR11 1 ;;
{{ step('LR15', 128-stride) }}
pack_channel:
SET LR7 LR0 ; SET LR9 LR0 ; SET LR14 LR6 ;;
pack_load:
LD.MULT R0 LR14 {{ cr.result }} ; SET LR13 LR14 ;;
INC LR13 {{ 4*chunks }} ; LD.MULT R1 LR13 {{ cr.result }} ;;
pack_lane:
MULT.EE LR9 CR1 0 LR0 {{ full }} CR15.H ; AGG.SUM.FIRST LR11 {{ cr.limits }}.L ; SET LR13 LR9 ; INC LR11 1 ;;
MULT.EE LR13 CR1 0 LR0 {{ full }} CR15.H ; AGG.SUM LR11 {{ cr.limits }}.L ; INC LR13 128 ; BEQ LR7 LR8 pack_channel_end ;;
BEQ LR11 LR12 pack_full ;;
pack_next:
BGE.S LR9 LR15 pack_wrap ; INC.MODP2 LR9 LR10 7 ; INC LR7 1 ;;
B pack_lane ;;
pack_wrap:
INC LR14 1 ; B pack_load ;;
pack_full:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ; SET LR11 LR0 ;;
INC LR2 1 ; DEC LR11 1 ; B pack_next ;;
pack_channel_end:
ADD LR6 LR6 {{ cr.widths }}.H ;;
BEQ LR6 LR5 pack_end ;;
BEQ LR11 LR12 pack_channel_full ;;
B pack_channel ;;
pack_channel_full:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR2 ; SET LR11 LR0 ;;
INC LR2 1 ; DEC LR11 1 ; B pack_channel ;;
pack_end:
{% if cout % 4 %}
BEQ LR3 {{ cr.limits }}.H pack_last ;;
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.H {{ qo }} {{ cr.out0 }} LR2 ;;
INC LR2 1 ; B group_done ;;
{% if cout % 4 %}
pack_last:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.H {{ qo }} {{ cr.out0 }} LR2 ;;
INC LR2 1 ;;
MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for i in range((4*out0_d3+127)//128 - ((cout%4)*out0_d3+127)//128) %}
ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR2 ;;
INC LR2 1 ;;
{% endfor %}
{% endif %}
group_done:
SET LR5 LR0 ; SET LR7 LR0 ; BLT.S LR3 {{ cr.limits }}.H output_channel ;;
INC LR1 {{ stride }} ;;
BLT.S LR1 {{ cr.size }}.H oy ;;
HALT ;;
