{% set k = out0_d2 // 128 %}
{% set pitch = (in0_d3 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_stats ~ '.L' %}
{% set ds = cr.full ~ '.L' %}

{% macro ptr(r,n) %}
SET {{ r }} CR0 ;;
{% if n %}INC {{ r }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro vec(op, reg='LR0', imm='CR1', fmt=q) -%}
MULT.VE {{ reg }} {{ imm }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro store(r,act='identity') -%}
ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.tmp }} {{ r }}
{%- endmacro %}
{% macro pair(r) %}
{{ store(r) }} ;;
LD.MULT R0 {{ r }} {{ cr.tmp }} ;;
{{ vec('SUB') }} ; INC {{ r }} 1 ; {{ store(r) }} ;;
{% endmacro %}
{% macro mul(op, slot='LR0', reg='R0') -%}
MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{% macro aggregate(slot, square=false, reg='') -%}
{% if square %}MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ q }}{% elif reg %}MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ ds }} {{ q }}{% else %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ ds }} {{ q }}{% endif %} ; AGG.SUM LR0 {{ ds }}
{%- endmacro %}
{% macro average() %}
{{ ptr('LR1',0) }}
{{ pair('LR1') }}
{{ ptr('LR1',0) }}
{% for a in range(2) %}
LD.MULT R0 LR1 {{ cr.tmp }} ; SET LR2 CR0 ;;
LD.MULT.CYCLIC LR2 {{ cr.stats }} LR0 ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if not a %}.FIRST{% endif %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.stats }} LR0 ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
{% macro product(a,na,b,nb,dest) %}
{{ ptr('LR1',a) }}
{% for i in range(na) %}
SET LR2 LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
{{ ptr('LR2',b) }}
LD.MULT R0 LR2 {{ cr.tmp }} ;;
{% for j in range(nb) %}
{{ mul('ADD.FIRST' if i == 0 and j == 0 else 'ADD') }}{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% endfor %}
{{ ptr('LR3',dest) }}
{{ pair('LR3') }}
{% endmacro %}
{% macro newton(n) %}
{{ product(6,n,6,n,8) }}
{{ product(4,2,8,2,10) }}
{# Correction factor (3 - variance * y^2) / 2. #}
{{ ptr('LR1',4) }}
LD.MULT R0 LR1 {{ cr.stats }} ;;
{{ vec('ADD.FIRST') }} ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.stats }} ;;
{{ vec('ADD') }} ;;
{{ ptr('LR1',10) }}
LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ ptr('LR2',3) }}
LD.MULT.CYCLIC LR2 {{ cr.stats }} LR0 ;;
{{ mul('SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ mul('SUB') }} ;;
{{ ptr('LR3',12) }}
{{ pair('LR3') }}
{{ product(6,n,12,2,6) }}
{% endmacro %}
{% macro position() %}
{% for i in range(2) %}
SET LR1 LR13 ; INC LR13 1 ; LD.MULT R0 LR1 {{ cr.residual }} ;;
{{ vec('ADD') }} ;;
{% endfor %}
{{ pair('LR8') }}
INC LR8 1 ;;
{% endmacro %}

{% for i in range(5) %}
{% if i %}INC LR1 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR1 ;;
{% endfor %}
SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
SET LR13 CR0 ; SET LR14 CR0 ;;
{{ ptr('LR15',128) }}
{{ ptr('LR8',20) }}
{{ ptr('LR10',k) }}
class_block:
{{ vec('ADD.FIRST',imm='CR0') }} ;;
{{ position() }}
DEC LR10 1 ;;
BNE LR10 CR0 class_block ;;
B norm ;;
y_loop:
SET LR11 CR0 ;;
token:
SET LR9 CR0 ; SET LR10 CR0 ; SET LR8 CR0 ;;
INC LR8 20 ;;
block:
{{ vec('ADD.FIRST',imm='CR0') }} ;;
SET LR7 LR12 ; SET LR6 CR0 ;;
INC LR6 {{ s0_cin }} ;;
channel:
SET LR4 CR0 ; SET LR3 LR7 ;;
INC LR4 {{ s0_kh }} ;;
scan:
LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR2 LR3 CR1 ;;
{% if pitch > 1 %}LD.MULT R1 LR2 {{ cr.in0 }} ;;{% endif %}
SET LR5 LR11 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0 ;;
SET LR2 LR11 ;;
INC LR2 {{ s0_kw - 1 }} ; DEC LR5 1 ;;
tap_loop:
{% for tap in range(4) %}
{% for digit in range(2) %}
MULT.RC.VE LR0 LR5 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0{% if loop.first %} ; INC LR5 1{% elif tap == 3 %} ; BLT.S LR5 LR2 tap_loop{% endif %} ;;
{% endfor %}
{% endfor %}
INC LR3 {{ pitch }} ; DEC LR4 1 ;;
BNE LR4 CR0 scan ;;
ADD LR7 LR7 {{ cr.plane }} ; DEC LR6 1 ;;
BNE LR6 CR0 channel ;;
{{ position() }}
INC LR10 1 ;;
{{ ptr('LR1',k) }}
BLT.S LR10 LR1 block ;;

norm:
{{ vec('ADD.FIRST',imm='CR0') }} ; SET LR8 CR0 ;;
INC LR8 20 ;;
{% for i in range(2*k) %}
SET LR2 LR8 ; INC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
{{ aggregate('LR0') }} ;;
{% endfor %}
{{ average() }}
{{ ptr('LR1',2) }}
{{ pair('LR1') }}
{{ ptr('LR1',2) }}
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
{{ ptr('LR8',20) }}
{% for i in range(k) %}
LD.MULT R0 LR8 {{ cr.tmp }} ; SET LR3 LR8 ;;
{{ vec('ADD.FIRST') }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
{{ vec('ADD') }} ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
{{ pair('LR8') }}
INC LR8 1 ;;
{% endfor %}

{{ vec('ADD.FIRST',imm='CR0') }} ; SET LR8 CR0 ;;
INC LR8 20 ;;
{% for i in range(k) %}
SET LR2 LR8 ; INC LR8 1 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
SET LR2 LR8 ; INC LR8 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
{{ aggregate('LR0',true) }} ;;
{{ aggregate('LR0',reg='R0') }} ;;
{{ aggregate('LR0',reg='R0') }} ;;
{% endfor %}
{{ average() }}
{{ ptr('LR1',2) }}
LD.MULT R0 LR1 {{ cr.stats }} ;;
{{ vec('ADD') }} ; INC LR1 4 ; {{ store('LR1','rsqrt') }} ;;
{{ ptr('LR1',4) }}
{{ pair('LR1') }}
{{ newton(1) }}
{{ newton(2) }}

{{ ptr('LR1',6) }}
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
{{ ptr('LR8',20) }}
SET LR9 CR0 ; SET LR10 CR0 ;;
INC LR10 {{ k }} ;;
affine_block:
SET LR1 LR9 ; LD.MULT R0 LR1 {{ cr.affine }} ;;
{{ mul('ADD.FIRST') }} ;;
{{ mul('ADD','LR15') }} ; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.affine }} ;;
{{ mul('ADD') }} ;;
{{ mul('ADD','LR15') }} ;;
{{ ptr('LR3',14) }}
{{ pair('LR3') }}
{{ ptr('LR3',14) }}
SET LR5 LR15 ;;
INC LR5 128 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR5 ; SET LR6 LR15 ;;
INC LR3 1 ; INC LR6 255 ;;
INC LR6 1 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR6 ;;
SET LR2 LR8 ; INC LR8 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
{{ mul('ADD.FIRST','LR5') }} ;;
{{ mul('ADD','LR6') }} ; SET LR2 LR8 ; INC LR8 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
{{ mul('ADD','LR5') }} ;;
{{ mul('ADD','LR6') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.affine }} ;;
{{ vec('ADD') }} ; INC LR9 2 ; LD.MULT R0 LR9 {{ cr.affine }} ;;
{{ vec('ADD') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
INC LR14 1 ; INC LR9 1 ; DEC LR10 1 ;;
BNE LR10 CR0 affine_block ;;

{{ ptr('LR1',k) }}
BEQ LR14 LR1 y_loop ;;
INC LR11 {{ s0_stride }} ;;
BLT.S LR11 {{ cr.end_lane }} token ;;
SET LR11 CR0 ; INC LR12 {{ s0_stride * pitch }} ;;
SET LR1 CR0 ;;
{% for off in range(0, ((s0_h-s0_kh)//s0_stride+1)*s0_stride*pitch, 255) %}
INC LR1 {{ [255, ((s0_h-s0_kh)//s0_stride+1)*s0_stride*pitch-off]|min }} ;;
{% endfor %}
BLT.S LR12 LR1 y_loop ;;
HALT ;;
