{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
DEC LR0 1 ;;
{% for i in range(5) %}
LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
SET LR0 CR0 ;;
row:
SET LR2 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
DEC LR5 1 ; DEC LR6 1 ;;
tile:
LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1 ;;
{% for i in range(3) %}
MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; LD.MULT.CYCLIC LR5 {{ cr.b }} LR0 ; INC LR5 1{% endif %} ;;
{% endfor %}
SET LR8 CR0 ; SET LR11 LR9 ; SET LR7 CR0 ;;
LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% if k % 128 == 0 and k <= 3968 %}
SET LR7 CR0 ;; INC LR7 126 ;;
chunk_fast:
SET LR8 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
scalar_fast:
{% for i in range(3) %}
MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 {% if loop.last %}; INC LR8 1 ; BLT.S LR8 LR7 scalar_fast{% endif %} ;;
{% endfor %}
{% for i in range(3) %}
MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1{% endif %} ;;
{% endfor %}
INC LR11 1 ; INC LR7 1 ;;
{% if k > 128 %}
SUB LR8 LR11 LR9 ;;
SET LR7 CR0 ;; INC LR7 {{ k // 128 }} ;;
BLT.S LR8 LR7 next_chunk ;; B finish ;;
next_chunk:
SET LR7 CR0 ;; INC LR7 126 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B chunk_fast ;;
{% endif %}
B finish ;;
{% else %}
tap:
LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 3 ;;
INC.MODP2 LR8 CR1 7 ; BEQ LR7 {{ cr.weight_end }} finish ;;
BNE LR8 CR0 tap ;;
INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B tap ;;
{% endif %}
finish:
{% macro silu() %}
{% set ds = cr.full ~ '.H' %}
{% if m == 1 %}
SET LR1 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
INC LR10 255 ;;
INC LR10 255 ;;
INC LR10 2 ;;
SET LR7 LR10 ;;
ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 5 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; DEC LR4 4 ; LD.MULT R0 LR4 {{ cr.neg }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ; DEC LR7 2 ;;
silu_sample:
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ iq }} {{ cr.tmp }} LR1 ; BLT.S LR1 LR7 silu_sample ;;
INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
silu_sum:
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; BLT.S LR1 LR7 silu_sum ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
INC LR7 2 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
INC LR4 7 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ; DEC LR4 4 ;;
LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; INC LR4 5 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ iq }} {{ cr.tmp }} LR7 ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; DEC LR7 2 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ; INC LR7 2 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
DEC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; DEC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
DEC LR4 4 ;;
INC LR7 1 ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
DEC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ oq }} {{ cr.tmp }} LR7 ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; SET LR4 CR0 ;;
INC LR4 13 ; LD.MULT.CYCLIC LR4 {{ cr.neg }} LR0 ;;
DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
SET LR10 CR1 ; SET LR7 CR0 ;;
{% else %}
SET LR4 CR0 ;; INC LR4 9 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% for i in range(31) %}
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR1 ;;
{% endfor %}
SET LR4 CR0 ;; INC LR4 23 ; LD.MULT R0 LR4 {{ cr.neg }} ; SET LR1 CR0 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
{% for i in range(32) %}
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 {% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
INC LR2 1 ;;
{% if n % 128 %}
BEQ LR2 LR12 last_tile ;;
{% endif %}
ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.plane }} LR3 ; B stored ;;
{% if n % 128 %}
last_tile:
ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ oq }} {{ cr.plane }} LR3 ;;
{% endif %}
stored:
ADD LR1 LR3 LR13 ;;
LD.MULT.CYCLIC LR3 {{ cr.plane }} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.plane }} LR1 ;;
INC LR3 1 ; BLT.S LR2 LR12 tile ;;
ADD LR9 LR9 {{ cr.pitch }} ; BLT.S LR3 LR14 row ;;
SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
SET LR14 CR0 ;; INC LR14 128 ;;
SET LR2 CR0 ;;
{% for i in range(((m + 127) // 128 + 254) // 255) %}
INC LR2 {{ [255, (m + 127) // 128 - 255 * i] | min }} ;;
{% endfor %}
transpose_channel:
SET LR7 CR0 ; SET LR11 LR5 ;;
transpose_block:
SET LR8 CR0 ; SET LR9 LR11 ;;
transpose_lane:
LD.MULT R0 LR9 {{ cr.plane }} ;;
MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ oq }} ; AGG.SUM.FIRST LR8 {{ cr.tail }}.H ; ADD LR9 LR9 LR12 ;;
SUB LR1 LR9 LR12 ;;
ADD LR1 LR1 LR13 ;;
LD.MULT R0 LR1 {{ cr.plane }} ;;
MULT.EE LR6 CR1 0 LR0 {{ ds }} {{ oq }} ; AGG.SUM LR8 {{ cr.tail }}.H ;;
INC LR8 1 ;; BLT.S LR8 LR10 transpose_lane ;;
{% if act_out0 == 'silu' %}{{ silu() }}{% endif %}
ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'silu' else 'generic' }} {{ cr.full }}.H {{ oq }} {{ cr.out0 }} LR3 ;;
INC LR3 1 ; INC LR7 1 ;;
{% if m > 128 %}
{% for i in range((128 * ((n + 127) // 128) + 254) // 255) %}
INC LR11 {{ [255, 128 * ((n + 127) // 128) - 255 * i] | min }} ;;
{% endfor %}
BLT.S LR7 LR2 transpose_block ;;
{% endif %}
INC LR6 1 ;;
{% if n > 128 %}
BNE LR6 LR14 channel_no_wrap ;;
SET LR6 CR0 ; INC LR5 1 ;;
channel_no_wrap:
{% endif %}
BLT.S LR3 LR15 transpose_channel ;;
HALT ;;
