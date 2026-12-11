{% set d = cr.full ~ '.L' %}
{% set q = cr.full ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro at(r,n) %}
SET {{r}} CR0 ;;
{% if n %}INC {{r}} {{n}} ;;{% endif %}
{% endmacro %}
{% macro vec(op='ADD', scalar='CR1', fmt=q) %}
MULT.VE LR0 {{scalar}} 0 LR0 {{d}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro cv(slot, op='ADD', scalar='CR1') %}
MULT.RC.VE {{slot}} {{scalar}} 0 LR0 {{d}} {{q}} ; ACC.{{op}}
{%- endmacro %}
{% macro vv(slot, op='ADD') %}
MULT.RC.VV {{slot}} R0 0 LR0 {{d}} {{q}} ; ACC.{{op}}
{%- endmacro %}
{% macro store(r, fn='identity', fmt=q, base=cr.tmp) %}
ACTIVATE.QUANTIZE {{fn}} {{d}} {{fmt}} {{base}} {{r}}
{%- endmacro %}
{# Retain a second byte row for the quantization residual. #}
{% macro split(r) %}
{{store(r)}} ;;
LD.MULT R0 {{r}} {{cr.tmp}} ;;
{{vec('SUB')}} ; INC {{r}} 1 ; {{store(r)}} ;;
{% endmacro %}
{% macro average() %}
SET LR9 CR0 ;;
{{split('LR9')}}
SET LR10 CR0 ; LD.MULT.CYCLIC LR0 {{cr.coeff}} LR0 ;; LD.MULT R0 LR0 {{cr.tmp}} ;;
{% for part in range(2) %}
{% for digit in range(3) %}
{{cv('LR0', 'ADD.FIRST' if part == 0 and digit == 0 else 'ADD', 'LR0')}}
{% if digit < 2 %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.coeff}} LR0
{% elif part == 0 %}; SET LR10 CR0 ; LD.MULT.CYCLIC LR0 {{cr.coeff}} LR0 ;; LD.MULT R0 LR9 {{cr.tmp}}
{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro sum_part() %}
LD.MULT R0 LR5 {{cr.tmp}} ;;
MULT.VE LR0 CR1 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ; INC LR5 1 ;;
{% endmacro %}

SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
SET LR1 {{cr.s0_m}} ;;
{{at('LR15',126)}}
{{at('LR11',128)}}
ADD LR12 LR11 LR11 ; SET LR9 CR0 ;;
{% for j in range(5) %}
{% if j %}INC LR9 1 ; {% endif %}LD.LUT {{j}} {{cr.lut_rsqrt}} LR9 ;;
{% endfor %}
token:
SET LR4 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;; SET LR10 LR3 ;;
{{at('LR14',16)}}
gemm_tile:
SET LR5 LR2 ; SET LR8 CR0 ; LD.MULT R0 LR13 {{cr.affine}} ;;
INC LR8 {{s0_k // 128}} ;;
{{vec('ADD.FIRST')}} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.affine}} ;;
{{vec()}} ; INC LR13 1 ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ;;
gemm_chunk:
SET LR7 CR0 ; LD.MULT R0 LR5 {{cr.in0}} ;;
DEC LR7 1 ;;
gemm_tap:
MULT.RC.VE LR0 LR7 0 LR0 {{d}} {{iq}} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ; INC LR7 1 ; BLT.S LR7 LR15 gemm_tap ;;
INC LR5 1 ; DEC LR8 1 ;; BNE LR8 CR0 gemm_chunk ;;
LD.MULT R0 LR10 {{cr.in1}} ;;
{{vec(fmt=cr.qf_in1 ~ '.L')}} ; INC LR10 1 ;;
{{split('LR14')}}
INC LR4 1 ; INC LR14 1 ;; BLT.S LR4 {{cr.tiles}} gemm_tile ;;

{{at('LR5',16)}}
SET LR4 CR0 ; {{vec('ADD.FIRST','CR0')}} ;;
mean_sum:
{{sum_part()}}
{{sum_part()}}
INC LR4 1 ;; BLT.S LR4 {{cr.tiles}} mean_sum ;;
{{average()}}
{{at('LR9',2)}}
{{split('LR9')}}
{{at('LR10',2)}}
LD.MULT.CYCLIC LR10 {{cr.tmp}} LR11 ;; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR12 ;;
{{at('LR5',16)}}
SET LR4 CR0 ; SET LR10 LR14 ;;
center:
LD.MULT R0 LR5 {{cr.tmp}} ;;
{{vec('ADD.FIRST')}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
{{vec()}} ;;
{{cv('LR11','SUB')}} ;;
{{cv('LR12','SUB')}} ;;
{{split('LR14')}}
INC LR14 1 ; INC LR4 1 ; INC LR5 1 ;; BLT.S LR4 {{cr.tiles}} center ;;

SET LR4 CR0 ; SET LR5 LR10 ; SET LR14 LR10 ; {{vec('ADD.FIRST','CR0')}} ;;
variance:
LD.MULT.CYCLIC LR5 {{cr.tmp}} LR11 ;;
INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR12 ;; LD.MULT R0 LR5 {{cr.tmp}} ;;
MULT.RC.VS LR11 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ;;
{% for i in range(2) %}
MULT.RC.VV LR11 R0 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ;;
{% endfor %}
MULT.RC.VS LR12 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ; INC LR5 1 ; INC LR4 1 ;;
BLT.S LR4 {{cr.tiles}} variance ;;
{{average()}}
{{at('LR10',3)}}
LD.MULT R0 LR10 {{cr.coeff}} ;;
{{vec()}} ; {{store('LR10','rsqrt')}} ;;
{# Newton correction to the rounded LUT seed: y + y*(1-v*y*y)/2. #}
LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
{{at('LR9',4)}}
{{split('LR9')}}
{{at('LR10',4)}}
LD.MULT.CYCLIC LR10 {{cr.tmp}} LR11 ;; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR12 ;;
INC LR9 1 ;;
MULT.RC.VS LR0 0 LR0 {{d}} {{q}} ; ACC.ADD.FIRST ;;
{{split('LR9')}}
LD.MULT R0 LR10 {{cr.coeff}} ;;
{{vec('ADD.FIRST')}} ; DEC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
{{vv('LR11','SUB')}} ;;
{{vv('LR12','SUB')}} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
{{vv('LR11','SUB')}} ; {{store('LR9')}} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.coeff}} LR11 ;;
LD.MULT R0 LR9 {{cr.tmp}} ;;
{{vv('LR0','ADD.FIRST')}} ; {{store('LR9')}} ;;
LD.MULT R0 LR9 {{cr.tmp}} ;;
{{vv('LR11','ADD.FIRST')}} ;;
{{cv('LR0')}} ;;
{{at('LR9',4)}}
{{split('LR9')}}
{{at('LR10',4)}}
LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR12 ;;
SET LR4 CR0 ; SET LR5 LR14 ; SET LR13 {{cr.tiles}} ;;
ADD LR13 LR13 LR13 ;;
ADD LR8 LR13 LR13 ;;
normalize:
{% for i in range(2) %}
LD.MULT R0 LR13 {{cr.affine}} ;;
{{vv('LR0','ADD.FIRST' if loop.first else 'ADD')}} ;;
{{vv('LR12')}} ; INC LR13 1 ;;
{% endfor %}
{{at('LR9',8)}}
{{split('LR9')}}
{{at('LR10',8)}}
{% for i in range(2) %}
LD.MULT.CYCLIC LR5 {{cr.tmp}} LR11 ;;
{% for j in range(2) %}
LD.MULT R0 {{'LR10' if j == 0 else 'LR9'}} {{cr.tmp}} ;;
{{vv('LR11','ADD.FIRST' if i == 0 and j == 0 else 'ADD')}} ;;
{% endfor %}
INC LR5 1 ;;
{% endfor %}
{% for i in range(2) %}
LD.MULT R0 LR8 {{cr.affine}} ;;
{{vec()}} ; INC LR8 1 ;;
{% endfor %}
{{store('LR3',act_out0 | default('identity'),cr.qf_out0 ~ '.L', cr.out0)}} ;;
INC LR3 1 ; INC LR4 1 ;; BLT.S LR4 {{cr.tiles}} normalize ;;
INC LR2 {{s0_k // 128}} ; DEC LR1 1 ;;
BNE LR1 CR0 token ;;
HALT ;;
