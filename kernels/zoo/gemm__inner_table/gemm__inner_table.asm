{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.full ~ '.H' %}
{% set chunks = (s0_k + 127) // 128 %}
{% macro imm(r,n) %}
 SET {{r}} CR0 ;;
 {% if n <= 255 %}INC {{r}} {{n}} ;;
 {% else %}
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
 {% endif %}
{% endmacro %}
{% macro lut(base,ptr) %}
{% for i in range(5) %}
{% if i %}INC {{ptr}} 1 ;{% endif %} LD.LUT {{ i }} {{base}} {{ptr}} ;;
{% endfor %}
{% endmacro %}
{% set tiles = (s0_n + 127)//128 %}
{% set samples = 4 %}
{% set tail = cr.ides ~ '.L' %}
SET LR0 CR0 ;;
{{ lut(cr.lut,'LR0') }}
SET LR0 CR0 ; SET LR14 CR0 ; SET LR10 CR0 ;; {{ imm('LR9',s0_m) }}
{{ imm('LR8', [128,s0_k] | min - 3) if s0_k >= 3 else '' }}
batch:
SET LR7 CR0 ; SET LR11 CR0 ;; {{ imm('LR15',tiles) }}
channel:
{% for p in range(3) %}
LD.MULT R0 LR7 {{ cr.b }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR7 1 ;;
{% endfor %}
SET LR4 LR14 ; SET LR5 LR11 ;;
DEC LR5 1 ;;
{% for chunk in range(chunks) %}
{% set width = [128, s0_k - chunk * 128] | min %}
LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR6 CR0 ;;
LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; DEC LR6 1 ;;
{% if width > 1 %}
{% if width != [128,s0_k] | min or s0_k == 2 %}
SET LR8 CR0 ;;
{% if width > 3 %}INC LR8 {{ width - 3 }} ;;{% elif width == 2 %}DEC LR8 1 ;;{% endif %}
{% endif %}
dot_{{ chunk }}:
MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR8 dot_{{ chunk }} ;;
{% endif %}
MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 {% if not loop.last %}; INC LR4 1{% endif %} ;;
{% endfor %}
{% if s0_k > 128 and 1 < s0_k % 128 %}{{ imm('LR8',125) }}{% endif %}
INC LR5 1 ;;
SET LR11 LR5 ;;
{# GELU(x) = relu(x) + GELU(-abs(x)). Keep the linear term off the table. #}
{{ imm('LR2',16) }}
ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR2 ;;
LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR2 ;;
LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; DEC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
MULT.VE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR2 2 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR2 ;;
LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR2 ;;
DEC LR2 3 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
{% for p in range(2) %}
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ;;
{% endfor %}
INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
{% for p in range(2) %}
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ;;
{% endfor %}
{{ imm('LR1',3*tiles) }} LD.MULT R0 LR1 {{ cr.b }} ;;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
INC LR1 1 ; LD.MULT R0 LR1 {{cr.b}} ; SET LR2 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.b}} ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.tmp}} LR2 ;;
{% for p in range(samples - 1) %}
MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR2 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.tmp}} LR2 ;;
{% endfor %}
INC LR1 1 ; LD.MULT R0 LR1 {{cr.b}} ; SET LR2 CR0 ;;
LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
{% for p in range(samples) %}
MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if not loop.last %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0{% endif %} ;;
{% endfor %}
INC LR2 {{19 - samples}} ; LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
DEC LR15 1 ;; BEQ LR15 CR0 gelu_tail ;;
{% macro save_gelu(mask) %}
ACTIVATE.QUANTIZE identity {{mask}} {{q}} {{cr.s0}} LR10 ;;
LD.MULT R0 LR10 {{cr.s0}} ;;
MULT.VE LR0 CR1 0 LR0 {{mask}} {{q}} ; ACC.SUB ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{mask}} {{q}} {{cr.s0}} LR10 ;;
INC LR10 1 ;;
{% endmacro %}
{{ save_gelu(ds) }} B channel ;;
gelu_tail:
{{ save_gelu(tail) }}
INC LR14 {{ chunks }} ; DEC LR9 1 ;;
BNE LR9 CR0 batch ;;
{{ lut('CR0','LR13') }}
{% set q = cr.full ~ '.H' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set one = cr.ides ~ '.H' %}
{% set tail = cr.ides ~ '.L' %}
{% set nc = (s1_channels+127)//128 %}
{% macro ld(r,base=cr.tmp) %}LD.MULT R0 {{r}} {{base}} ;;{% endmacro %}
{% macro cy(r,slot='LR0',base=cr.tmp) %}LD.MULT.CYCLIC {{r}} {{base}} {{slot}} ;;{% endmacro %}
{% macro vec(op,mask=ds,fmt=q) %}MULT.VE LR0 CR1 0 LR0 {{mask}} {{fmt}} ; ACC.{{op}} ;;{% endmacro %}
{% macro vv(op,slot='LR0',mask=ds) %}MULT.RC.VV {{slot}} R0 0 LR0 {{mask}} {{q}} ; ACC.{{op}} ;;{% endmacro %}
{% macro store(r,mask=ds,act='identity') %}ACTIVATE.QUANTIZE {{act}} {{mask}} {{q}} {{cr.tmp}} {{r}} ;;{% endmacro %}
{% macro split(r,n,mask=ds) %}
{% for p in range(n) %}
{{ store(r,mask) }}
{% if not loop.last %}{{ ld(r) }} {{ vec('SUB',mask) }}{% endif %}
INC {{r}} 1 ;;
{% endfor %}
{% endmacro %}
SET LR4 CR0 ; SET LR10 CR0 ; SET LR11 CR1 ;;
{{ imm('LR15',s1_rows) }} {{ imm('LR2',128) }} ADD LR12 LR2 LR2 ;;
norm:
SET LR5 LR4 ;;
{% for i in range(2*nc) %}
{% set mask = tail if i//2 == nc-1 else ds %}
{% if loop.first %}{{ ld('LR5',cr.s0) }}{% endif %}
MULT.VE LR0 CR1 0 LR0 {{mask}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{mask}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.s0}}{% endif %} ;;
{% endfor %}
{{ imm('LR7',3) }} {{ split('LR7',3,one) }}
{{ cy('LR0','LR0',cr.scalars) }} {{ cy('LR11','LR2',cr.scalars) }} DEC LR7 3 ;;
{% for p in range(3) %}
{{ ld('LR7') }} {{ vv('ADD.FIRST' if loop.first else 'ADD','LR0',one) }} {{ vv('ADD','LR2',one) }} INC LR7 1 ;;
{% endfor %}
SET LR7 CR0 ;; {{ split('LR7',3,one) }}
SET LR5 LR4 ;; {{ imm('LR6',16) }} {{ imm('LR3',nc) }}
center:
{{ ld('LR5',cr.s0) }}
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.s0}} ;;
{{ vec('ADD') }} SET LR7 CR0 ;;
{% for p in range(3) %}
{{ ld('LR7') }} MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR7 1 ;;
{% endfor %}
{{ split('LR6',2) }} INC LR5 1 ; DEC LR3 1 ;; BNE LR3 CR0 center ;;
SET LR4 LR5 ;; {{ imm('LR6',16) }} {{ imm('LR3',nc) }}
MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
{% macro squares(mask) %}
{{ cy('LR6') }} INC LR6 1 ;; {{ ld('LR6') }}
MULT.RC.VS LR0 0 LR0 {{mask}} {{q}} ; AGG.SUM LR0 {{mask}} ;;
{% for p in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{mask}} {{q}} ; AGG.SUM LR0 {{mask}} ;;{% endfor %}
{{ cy('LR6') }} MULT.RC.VS LR0 0 LR0 {{mask}} {{q}} ; AGG.SUM LR0 {{mask}} ; INC LR6 1 ;;
{% endmacro %}
DEC LR3 1 ;; BEQ LR3 CR0 square_tail ;;
square:
{{ squares(ds) }} DEC LR3 1 ;; BNE LR3 CR0 square ;;
square_tail:
{{ squares(tail) }}
{{ imm('LR7',2) }}
{% for p in range(2) %}{{ ld('LR7',cr.scalars) }} {{ vec('ADD',one) }} INC LR7 1 ;;{% endfor %}
{{ store('LR7',one,'rsqrt') }}
{# Refine the seed using the unrounded variance and retain two scale digits. #}
{{ imm('LR7',10) }} {{ split('LR7',2,one) }}
{{ imm('LR7',4) }} {{ cy('LR7') }}
MULT.RC.VS LR0 0 LR0 {{one}} {{q}} ; ACC.ADD.FIRST ;;
{{ imm('LR7',12) }} {{ split('LR7',2,one) }} DEC LR7 2 ;;
{{ cy('LR7') }} INC LR7 1 ;; {{ cy('LR7','LR2') }}
{{ imm('LR7',4) }} {{ ld('LR7',cr.scalars) }} {{ vec('ADD.FIRST',one) }}
INC LR7 6 ;;
{% for p in range(2) %}
{{ ld('LR7') }} {{ vv('SUB','LR0',one) }} {{ vv('SUB','LR2',one) }} INC LR7 1 ;;
{% endfor %}
INC LR7 2 ;; {{ split('LR7',2,one) }} DEC LR7 2 ;;
{{ cy('LR7') }} INC LR7 1 ;; {{ cy('LR7','LR2') }}
{{ imm('LR7',4) }} {{ ld('LR7') }}
{{ vv('ADD.FIRST','LR0',one) }} {{ vv('ADD','LR2',one) }}
{{ split('LR7',2,one) }}
{{ imm('LR6',16) }} {{ imm('LR3',nc) }} SET LR8 CR0 ;;
affine:
{{ cy('LR6') }} INC LR6 1 ;; {{ cy('LR6','LR2') }} INC LR6 1 ;;
{% for p in range(3) %}
{{ ld('LR8',cr.gamma) }} {{ vv('ADD.FIRST' if loop.first else 'ADD') }} {{ vv('ADD','LR2') }} INC LR8 1 ;;
{% endfor %}
{{ imm('LR7',8) }} {{ split('LR7',2) }} DEC LR7 2 ;;
{{ cy('LR7') }} INC LR7 1 ;; {{ cy('LR7','LR2') }} DEC LR7 5 ;;
{% for p in range(2) %}
{{ ld('LR7') }}
{% for slot in ['LR0','LR2'] %}
MULT.RC.VE {{slot}} LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if p == 0 and loop.first %}.FIRST{% endif %} ;;
{% endfor %}
INC LR7 1 ;;
{% endfor %}
DEC LR8 3 ;;
{% for p in range(3) %}{{ ld('LR8',cr.beta) }} {{ vec('ADD') }} INC LR8 1 ;;{% endfor %}
DEC LR3 1 ;; BEQ LR3 CR0 norm_tail ;;
ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR10 ;;
INC LR10 1 ; B affine ;;
norm_tail:
ACTIVATE.QUANTIZE identity {{tail}} {{oq}} {{cr.out0}} LR10 ;;
INC LR10 1 ; DEC LR15 1 ;; BNE LR15 CR0 norm ;;
HALT ;;
