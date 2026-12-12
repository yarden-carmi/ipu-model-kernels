{% set ds = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set q = cr.workq ~ '.L' %}
{% set sampleq = cr.workq ~ '.H' %}
{% set tiles = s0_n // 128 %}
{% set chunks = (s0_k + 127) // 128 %}
{% macro num(r,n) %}
    SET {{r}} CR0 ;;
    {% if n <= 255 %}{% if n %}INC {{r}} {{n}} ;;{% endif %}
    {% else %}{% for bit in range(n.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}{% endif %}
{% endmacro %}
{% macro lut(base) %}
    SET LR7 CR0 ;;
    {% for i in range(5) %}
    {% if not loop.first %}INC LR7 1 ;{% endif %} LD.LUT {{i}} {{base}} LR7 ;;
    {% endfor %}
{% endmacro %}
{% macro v(op,fmt=q,scalar='CR1') %}MULT.VE LR0 {{scalar}} 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}}{% endmacro %}
{% macro rc(slot,scalar,op,fmt=q) %}MULT.RC.VE {{slot}} {{scalar}} 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}}{% endmacro %}
{% macro store(ptr,fmt=q,valid=ds,act='identity') %}ACTIVATE.QUANTIZE {{act}} {{valid}} {{fmt}} {{cr.tmp}} {{ptr}}{% endmacro %}
{% macro load(ptr,reg='R0',base=cr.tmp) %}LD.MULT {{reg}} {{ptr}} {{base}}{% endmacro %}
{% macro cyc(ptr,slot='LR0',base=cr.tmp) %}LD.MULT.CYCLIC {{ptr}} {{base}} {{slot}}{% endmacro %}
{% macro wl() %}{{cyc('LR12','LR0',cr.matrix)}} ; INC LR12 1{% endmacro %}
{% macro split(ptr,valid=ds,count=2) %}
    {{store(ptr,q,valid)}} ;;
    {% for j in range(count-1) %}
    {{load(ptr)}} ;;
    {{v('SUB')}} ; INC {{ptr}} 1 ; {{store(ptr,q,valid)}} ;;
    {% endfor %}
{% endmacro %}
{% macro ctrl(i) %}
    {{num('LR7',i)}} {{load('LR7','R0',cr.controls)}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR13 1 ;;
    {{num('LR15',s0_m)}} {{num('LR3',128)}} {{num('LR4',256)}}
row:
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR6 CR0 ;;
    DEC LR12 1 ;;
    {{lut(cr.lut)}}
tile:
    {{wl()}} ; SET LR2 LR14 ;;
    {% for j in range(3) %}
    {{rc('LR0','CR1','ADD.FIRST' if loop.first else 'ADD',iq)}} ; {{wl()}} ;;
    {% endfor %}
    {{num('LR10',chunks)}}
chunk:
    {{load('LR2','R0',cr.in0)}} ; DEC LR10 1 ;;
    SET LR9 CR0 ; SET LR8 CR0 ; INC LR2 1 ;;
    DEC LR9 1 ; INC LR8 126 ;;
    {% if s0_k % 128 %}
    BNE LR10 CR0 lane ;;
    {% if s0_k % 128 == 1 %}B final_lane ;;
    {% else %}
    {{num('LR8',s0_k % 128-2)}}
    {% endif %}{% endif %}
lane:
    INC LR9 1 ; {{rc('LR0','LR9','ADD',iq)}} ; {{wl()}} ;;
    {{rc('LR0','LR9','ADD',iq)}} ; {{wl()}} ;;
    {{rc('LR0','LR9','ADD',iq)}} ; {{wl()}} ; BLT.S LR9 LR8 lane ;;
final_lane:
    INC LR9 1 ; {{rc('LR0','LR9','ADD',iq)}} ; {{wl()}} ;;
    {{rc('LR0','LR9','ADD',iq)}} ; {{wl()}} ;;
    {{rc('LR0','LR9','ADD',iq)}} ; BEQ LR10 CR0 gelu ;;
    {{wl()}} ; B chunk ;;
gelu:
    {# GELU(x) = relu(x) + GELU(-abs(x)). Keep the linear tail out of
       the sampled table so its scale cannot erase the small correction. #}
    {{num('LR8',8)}} {{split('LR8',ds,3)}}
    DEC LR8 2 ; {{load('LR8')}} ;;
    {{v('ADD.FIRST')}} ; INC LR8 1 ; {{load('LR8')}} ;;
    {{v('ADD')}} ; INC LR8 1 ; {{load('LR8')}} ;;
    {{v('ADD')}} ;;
    {{v('MAX',q,'CR0')}} ;;
    {{num('LR8',56)}} {{split('LR8',ds,3)}}
    {{num('LR8',8)}}
    {% for j in range(3) %}
    {{load('LR8')}} ;;
    {{v('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR8 1 ;;
    {% endfor %}
    {{num('LR8',56)}}
    {% for j in range(3) %}
    {{load('LR8')}} ;;
    {{v('SUB')}} ;;
    {{v('SUB')}} ; INC LR8 1 ;;
    {% endfor %}
    {{ctrl(0)}} {{v('MAX')}} ;;
    {{ctrl(1)}} {{num('LR8',64)}}
    {{v('ADD')}} ; {{store('LR8',sampleq,ds,'generic')}} ;;
    {{ctrl(2)}} {{num('LR9',126)}}
gelu_sample:
    {{v('ADD')}} ; INC LR8 1 ; {{store('LR8',sampleq,ds,'generic')}} ; BLT.S LR8 LR9 gelu_sample ;;
    DEC LR8 63 ; {{cyc('LR8')}} ;;
    {{rc('LR0',cr.sample_scale,'ADD.FIRST',sampleq)}} ; INC LR8 1 ; {{cyc('LR8')}} ;;
gelu_sum:
    {{rc('LR0',cr.sample_scale,'ADD',sampleq)}} ; INC LR8 1 ; {{cyc('LR8')}} ; BLT.S LR8 LR9 gelu_sum ;;
    {{rc('LR0',cr.sample_scale,'ADD',sampleq)}} ;;
    {{num('LR8',58)}}
    {% for j in range(3) %}
    {{load('LR8')}} ;;
    {{v('ADD')}} ; DEC LR8 1 {% if loop.last %}; {{store('LR6')}}{% endif %} ;;
    {% endfor %}
    {{load('LR6')}} ; SET LR8 LR6 ;;
    {{v('SUB')}} ; INC LR8 48 ; {{store('LR8')}} ;;
    INC LR6 1 ; INC LR11 1 ;;
    {# One tile per iteration; store the rounded GELU row for layer norm. #}
    {{num('LR8',tiles)}} BLT.S LR11 LR8 tile ;;

    {# Reduce across channels, then encode the scalar mean in two digits. #}
    SET LR6 CR0 ;;
    {% for j in range(tiles) %}
    {{load('LR6')}} ; SET LR8 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ds}} ; INC LR8 48 ; {{load('LR8')}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR6 1 ;;
    {% endfor %}
    {{num('LR8',12)}} {{split('LR8',one)}}
    {{cyc('LR8','LR3')}} ;;
    DEC LR8 1 ; {{cyc('LR8')}} ;;
    {% for j in range(2) %}
    {{ctrl(4+j)}}
    {{rc('LR0','LR0','ADD.FIRST' if loop.first else 'ADD')}} ;;
    {{rc('LR3','LR0','ADD')}} ;;
    {% endfor %}
    {{split('LR8',one)}}

    {# Every centered tile is stored as high and residual pieces. #}
    {{load('LR8','R1')}} ;;
    DEC LR8 1 ; {{load('LR8')}} ;;
    {{num('LR7',7)}} {{cyc('LR7','LR4',cr.controls)}} ;;
    SET LR6 CR0 ;; {{num('LR8',32)}} {{num('LR11',tiles)}}
center:
    {{cyc('LR6','LR3')}} ; SET LR7 LR6 ;;
    {{rc('LR3','CR1','ADD.FIRST')}} ; INC LR7 48 ; {{cyc('LR7','LR3')}} ;;
    {{rc('LR3','CR1','ADD')}} ; INC LR6 1 ;;
    {{rc('LR4','LR0','SUB')}} ;;
    {{rc('LR4','LR3','SUB')}} ; SET LR7 LR8 ; {{store('LR8')}} ;;
    {{cyc('LR8','LR3')}} ;;
    {{rc('LR3','CR1','SUB')}} ; INC LR8 1 ; {{store('LR8')}} ;;
    INC LR8 1 ; BLT.S LR6 LR11 center ;;

    {# Sum the squares of the centered values, including the cross term. #}
    {{num('LR8',32)}} SET LR6 CR0 ;;
    DEC LR11 1 ;;
    {{v('ADD.FIRST',q,'CR0')}} ;;
variance:
    {{cyc('LR8')}} ;;
    INC LR8 1 ; {{load('LR8')}} ;;
    MULT.RC.VS LR0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR8 1 ;;
    {% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ;;
    {% endfor %}
    DEC LR8 1 ; {{cyc('LR8')}} ;;
    MULT.RC.VS LR0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR8 1 ; INC LR6 1 ; BLT.S LR6 LR11 variance ;;
    {{ctrl(6)}} MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{one}} ;;
    {{lut(cr.lut_rsqrt)}} {{num('LR8',14)}} {{store('LR8',q,one,'rsqrt')}} ;;

    {# One Newton correction of the scalar rsqrt seed. #}
    INC LR8 1 ;; {{split('LR8',one)}}
    {{num('LR8',14)}} {{cyc('LR8','LR4')}} ;;
    MULT.RC.VS LR4 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR8 3 ; {{store('LR8',q,one)}} ;;
    {{load('LR8')}} ;;
    {{v('SUB')}} ; INC LR8 1 ; {{store('LR8',q,one)}} ;;
    {{cyc('LR8','LR3')}} ;;
    DEC LR8 1 ; {{cyc('LR8')}} ;;
    {{ctrl(8)}} {{v('ADD.FIRST')}} ;;
    {{num('LR8',15)}}
    {% for j in range(2) %}
    {{load('LR8')}} ;;
    {% for slot in ['LR0','LR3'] %}
    {{rc(slot,'LR0','SUB',q)}} ;;
    {% endfor %}
    INC LR8 1 ;;
    {% endfor %}
    {# Form (3 - variance*seed^2) * (seed/2). #}
    {{ctrl(8)}} {{v('ADD')}} ;;
    {{num('LR8',19)}} {{split('LR8',one)}}
    {{ctrl(3)}}
    {{rc('LR4','LR0','ADD.FIRST')}} ; INC LR8 1 ; {{store('LR8',q,one)}} ;;
    {{cyc('LR8','LR4')}} ;;
    DEC LR8 2 ; {{load('LR8')}} ;;
    {{rc('LR4','LR0','ADD.FIRST')}} ; INC LR8 1 ; {{load('LR8')}} ;;
    {{rc('LR4','LR0','ADD')}} ;;
    {{num('LR8',21)}} {{split('LR8',one)}}

    {# Normalize, apply per-channel gamma and beta, and store along channels. #}
    {{load('LR8','R1')}} ;;
    DEC LR8 1 ; {{load('LR8')}} ;;
    {{num('LR8',32)}} SET LR6 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
output:
    {% for j in range(2) %}
    {{cyc('LR8')}} ;;
    {{rc('LR0','LR0','ADD.FIRST' if loop.first else 'ADD')}} ; INC LR8 1 ;;
    {{rc('LR0','LR3','ADD')}} ;;
    {% endfor %}
    {{num('LR7',24)}} {{split('LR7')}}
    {{cyc('LR7','LR3')}} ;;
    DEC LR7 1 ; {{cyc('LR7')}} ;;
    {% for j in range(3) %}
    {{load('LR5','R0',cr.affine)}} ; INC LR5 1 ;;
    {% for slot in ['LR0','LR3'] %}
    MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if j == 0 and loop.first %}.FIRST{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% for j in range(3) %}
    {{load('LR5','R0',cr.affine)}} ; INC LR5 1 ;;
    {{v('ADD')}} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR13 ; INC LR13 1{% endif %} ;;
    {% endfor %}
    {{num('LR7',21)}} {{load('LR7')}} ;;
    INC LR7 1 ; {{load('LR7','R1')}} ; INC LR6 1 ; BLT.S LR6 LR11 output ;;
    INC LR14 {{chunks}} ; DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    HALT ;;
