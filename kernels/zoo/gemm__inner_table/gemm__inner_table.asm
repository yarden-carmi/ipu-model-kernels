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
{% set chunks = k // 128 %}
{% if chunks <= 31 %}
SET LR7 CR0 ;; INC LR7 {{ chunks }} ;;
BLT.S LR8 LR7 next_chunk ;; B finish ;;
next_chunk:
SET LR7 CR0 ;; INC LR7 126 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B chunk_fast ;;
{% endif %}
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
{% if act_out0 == 'silu' %}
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
INC LR2 1 ;;
{% if n % 128 %}
BEQ LR2 LR12 last_tile ;;
{% endif %}
ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'silu' else 'generic' }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
{% if n % 128 %}
last_tile:
ACTIVATE.QUANTIZE {{ 'identity' if act_out0 == 'silu' else 'generic' }} {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ;;
{% endif %}
stored:
INC LR3 1 ; BLT.S LR2 LR12 tile ;;
ADD LR9 LR9 {{ cr.pitch }} ; BLT.S LR3 LR14 row ;;
HALT ;;
