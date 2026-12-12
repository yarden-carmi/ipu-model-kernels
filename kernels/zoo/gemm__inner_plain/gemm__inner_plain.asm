{% set f = cr.ctrl ~ '.H' %}
{% set t = cr.tail ~ '.L' %}
{% set one = cr.tail ~ '.H' %}
{% set q = cr.fmt ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set k = (in0_d2 + 127)//128 %}
{% set n = (out0_d2 + 127)//128 %}

{% macro num(r,x) %}
SET {{r}} CR0 ;;
INC {{r}} {{x}} ;;
{% endmacro %}
{% macro st(r,ds=f,act='identity',fmt=q,base=cr.stage) %}
ACTIVATE.QUANTIZE {{act}} {{ds}} {{fmt}} {{base}} {{r}}
{%- endmacro %}
{% macro ld(r,base=cr.stage,dst='R0') %}LD.MULT {{dst}} {{r}} {{base}}{% endmacro %}
{% macro v(op,fmt=q,r='LR0',c='CR1') %}
MULT.VE {{r}} {{c}} 0 LR0 {{f}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro split(r,ds=f,count=3) %}
{{st(r,ds)}} ;;
{% for p in range(count-1) %}
{{ld(r)}} ;;
{{v('SUB')}} ; INC {{r}} 1 ; {{st(r,ds)}} ;;
{% endfor %}
{% endmacro %}
{% macro dots(tag,ds) %}
{% set width = 128 if tag == 'full' else (out0_d2-1)%128+1 %}
{# Keep each input K row resident while visiting this chunk's output lanes. #}
{{v('ADD.FIRST',qi,c='CR0')}} ;;
SET LR9 LR4 ; SET LR14 CR0 ;;
INC LR14 {{k}} ; SET LR11 CR0 ;;
{% if width >= 3 %}INC LR11 {{width-3}} ;;
{% elif width == 2 %}DEC LR11 1 ;;
{% endif %}
k_{{tag}}:
LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; SET LR10 CR0 ;;
{{ld('LR8',cr.weight)}} ; DEC LR10 1 ;;
{% if width > 1 %}
dot_{{tag}}:
MULT.RC.VV LR0 R0 0 LR0 {{f}} {{qi}} ; AGG.SUM LR10 {{f}} ; INC LR10 1 ; INC LR8 1 ; {{ld('LR8',cr.weight)}} ; BLT.S LR10 LR11 dot_{{tag}} ;;
{% endif %}
MULT.RC.VV LR0 R0 0 LR0 {{f}} {{qi}} ; AGG.SUM LR10 {{f}} ; INC LR10 1 ; INC LR8 1 ; INC LR9 1 ;;
DEC LR14 1 ; BNE LR14 CR1 k_{{tag}} ;;
{{ld('LR7',cr.coeff)}} ; SET LR15 LR7 ;;
{% for p in range(3) %}
{{v('ADD')}} ; INC LR15 1 ; {{ld('LR15',cr.coeff) if not loop.last else ld('LR12',cr.in1)}} ;;
{% endfor %}
{{v('ADD',qr)}} ; INC LR12 1 ;;
{{split('LR6',ds)}}
INC LR6 1 ; INC LR7 9 ;;
{% endmacro %}

{% macro average(dest) %}
SET LR15 CR0 ; {{split('LR15',one)}}
SET LR15 CR0 ; {{v('ADD.FIRST',c='CR0')}} ;;
{% for p in range(3) %}
LD.MULT.CYCLIC LR15 {{cr.stage}} LR0 ; SET LR10 CR0 ;;
{{ld('LR10',cr.coeff)}} ;;
{% for j in range(3) %}
MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD{% if not loop.last %} ; INC LR10 1 ; {{ld('LR10',cr.coeff)}}{% endif %} ;;
{% endfor %}
INC LR15 1 ;;
{% endfor %}
{% if dest==8 %}
{{num('LR10',3)}}
{{ld('LR10',cr.coeff)}} ;;
{{v('ADD')}} ;;
{% endif %}
{{num('LR15',dest)}}
{{split('LR15',one)}}
{% endmacro %}

{% macro reduce_x(ds) %}
{% for p in range(3) %}
{{ld('LR6')}} ;;
MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro center(ds) %}
SET LR9 LR6 ; {{num('LR10',4)}}
{% for p in range(3) %}
{{ld('LR9')}} ;;
{{v('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR9 1 ;;
{% endfor %}
{% for p in range(3) %}
{{ld('LR10')}} ;;
MULT.EE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR10 1 ;;
{% endfor %}
{{split('LR6',ds)}}
INC LR6 1 ;;
{% endmacro %}
{% macro variance(ds) %}
{% for r in ['LR0','LR1','LR2'] %}
LD.MULT.CYCLIC LR6 {{cr.stage}} {{r}} ;;
INC LR6 1 ;;
{% endfor %}
{% for i in range(3) %}
MULT.RC.VS LR{{i}} 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{ds}} ;;
{% for j in range(i+1,3) %}
SET LR10 LR6 ;;
DEC LR10 {{3-j}} ;;
{{ld('LR10')}} ;;
{% for repeat in range(2) %}
MULT.RC.VV LR{{i}} R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{ds}} ;;
{% endfor %}
{% endfor %}
{% endfor %}
{% endmacro %}

{# Scalar Newton step: y <- y + y * (1 - v*y*y)/2. #}
{% macro refine() %}
{{num('LR9',12)}}
LD.MULT.CYCLIC LR9 {{cr.stage}} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
{{num('LR15',16)}}
{{split('LR15',one,2)}}
{{num('LR10',4)}}
{{ld('LR10',cr.coeff)}} ;;
{{v('ADD.FIRST')}} ;;
{{num('LR15',16)}}
{% for p in range(2) %}
LD.MULT.CYCLIC LR15 {{cr.stage}} LR1 ;;
INC LR15 1 ;;
{{num('LR10',8)}}
{% for j in range(3) %}
{{ld('LR10')}} ;;
MULT.RC.VV LR1 R0 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR10 1 ;;
{% endfor %}
{% endfor %}
{{num('LR15',20)}}
{{split('LR15',one,2)}}
{{num('LR15',20)}}
{{v('ADD.FIRST',c='CR0')}} ;;
{% for p in range(2) %}
{{ld('LR15')}} ;;
MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR15 1 ;;
{% endfor %}
{{st('LR15',one)}} ;;
LD.MULT.CYCLIC LR15 {{cr.stage}} LR1 ; {{num('LR10',5)}}
{{ld('LR10',cr.coeff)}} ;;
MULT.RC.VE LR1 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD.FIRST ;;
MULT.RC.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ;;
{{split('LR9',one,2)}}
{% endmacro %}

{% macro affine(ds) %}
{% for r in ['LR0','LR1','LR2'] %}
LD.MULT.CYCLIC LR6 {{cr.stage}} {{r}} ;;
INC LR6 1 ;;
{% endfor %}
{{num('LR10',12)}}
{% for j in range(2) %}
{{ld('LR10')}} ;;
{% for p in range(3) %}
MULT.RC.VE LR{{p}} LR0 0 LR0 {{f}} {{q}} ; ACC.ADD{% if j==0 and p==0 %}.FIRST{% endif %} ;;
{% endfor %}
INC LR10 1 ;;
{% endfor %}
{{num('LR15',24)}}
{{split('LR15',ds)}}
{% for p in range(3) %}
{{num('LR15',24+p)}}
LD.MULT.CYCLIC LR15 {{cr.stage}} LR0 ; SET LR10 LR7 ;;
{% for j in range(3) %}
{{ld('LR10',cr.coeff)}} ;;
MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; ACC.ADD{% if j==0 and p==0 %}.FIRST{% endif %} ; INC LR10 1 ;;
{% endfor %}
{% endfor %}
{% for j in range(3) %}
{{ld('LR10',cr.coeff)}} ;;
{{v('ADD')}} ; INC LR10 1 ;;
{% endfor %}
{{st('LR5',ds,act_out0|default('identity'),qo,cr.out0)}} ; INC LR7 9 ;;
INC LR5 1 ;;
{% endmacro %}

{% macro chunks(tag,body) %}
{{num('LR6',32)}}
{% if n>1 %}
{{num('LR13',n-1)}}
{{tag}}_full:
{{body(f)}}
DEC LR13 1 ; BNE LR13 CR1 {{tag}}_full ;;
{% endif %}
{{body(t)}}
{% endmacro %}

SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{{num('LR1',128)}}
ADD LR2 LR1 LR1 ;;
SET LR15 CR0 ;;
{% for j in range(5) %}
{% if j %}INC LR15 1 ;{% endif %} LD.LUT {{j}} {{cr.lut_rsqrt}} LR15 ;;
{% endfor %}
row:
SET LR8 CR0 ; SET LR12 LR5 ;;
{{num('LR6',32)}}
{{num('LR7',8)}}
{% if n>1 %}
{{num('LR13',n-1)}}
gemm_full:
{{dots('full',f)}}
DEC LR13 1 ; BNE LR13 CR1 gemm_full ;;
{% endif %}
{{dots('tail',t)}}
{{v('ADD.FIRST',c='CR0')}} ;;
{{chunks('sum',reduce_x)}}
{{average(4)}}
{{chunks('center',center)}}
{{v('ADD.FIRST',c='CR0')}} ;;
{{chunks('variance',variance)}}
{{average(8)}}
{# Recover variance after the split before taking its reciprocal square root. #}
{{num('LR15',8)}}
{% for j in range(2) %}
{{ld('LR15')}} ;;
{{v('ADD')}} ; INC LR15 1 ;;
{% endfor %}
{{num('LR9',12)}}
{{st('LR9',one,'rsqrt')}} ;;
{{refine()}}
{{num('LR7',11)}}
{{chunks('affine',affine)}}
INC LR4 {{k}} ; BLT.S LR5 {{cr.rows}} row ;;
HALT ;;
