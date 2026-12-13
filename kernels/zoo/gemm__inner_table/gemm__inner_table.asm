{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set q = cr.qf_affine ~ '.L' %}
{% set f = 'CR15.L' %}
{% set s = cr.ides ~ '.L' %}
{% set t = cr.ides ~ '.H' %}
{% macro imm(r,n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1,-1,-1) %}
        {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
        {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro lut(base) %}
    SET LR5 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{base}} LR5 {% if i %}; INC LR5 1{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro mac(src,op='ADD',extra='') %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{f}} {{iq}} ; ACC.{{op}} ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{extra}} ;;
{% endmacro %}
{% macro tap(src,op='ADD',extra='',step='') %}
    {{mac(src,op,step)}} {{mac(src,'ADD',extra)}}
{% endmacro %}
{% macro ld(ptr,base=cr.tmp) %}LD.MULT R0 {{ptr}} {{base}} ;;{% endmacro %}
{% macro cy(ptr,slot='LR0') %}LD.MULT.CYCLIC {{ptr}} {{cr.tmp}} {{slot}} ;;{% endmacro %}
{% macro vec(op,ds=f,fmt=q) %}MULT.VE LR0 CR1 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}} ;;{% endmacro %}
{% macro vv(op,slot='LR0',ds=f) %}MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; ACC.{{op}} ;;{% endmacro %}
{% macro store(ptr,ds,fmt=q,act='identity',base=cr.tmp) %}ACTIVATE.QUANTIZE {{act}} {{ds}} {{fmt}} {{base}} {{ptr}} ;;{% endmacro %}
{% macro split(ptr,ds) %}
    {{store(ptr,ds)}} {{ld(ptr)}} {{vec('SUB',ds)}} INC {{ptr}} 1 ;;
    {{store(ptr,ds)}} INC {{ptr}} 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    {{imm('LR15',s1_rows)}}
row:
    {{imm('LR7',127)}}
    {{lut(cr.lut)}}
    SET LR11 CR0 ; SET LR12 {{cr.tiles}} ; SET LR10 CR0 ;;
tile:
    LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ;;
    SET LR9 LR14 ; SET LR8 CR0 ;;
    DEC LR9 1 ;;
    {{tap('CR1','ADD.FIRST')}}
    {% if s0_k >= 128 %}
    {{imm('LR8',s0_k // 128)}}
chunk:
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR6 CR0 ; INC LR9 1 ;;
    DEC LR6 1 ;;
lane:
    {{tap('LR6','ADD','; BLT.S LR6 LR7 lane','; INC LR6 1')}}
    DEC LR8 1 ;; BNE LR8 CR0 chunk ;;
    {% endif %}
    {% if s0_k % 128 %}
    {{imm('LR8',s0_k % 128)}}
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR6 CR0 ; INC LR9 1 ;;
    DEC LR6 1 ;;
tail_lane:
    {{tap('LR6','ADD','; DEC LR8 1 ; BNE LR8 CR1 tail_lane','; INC LR6 1')}}
    {% endif %}
    {# GELU(x) = max(x, 0) + GELU(-abs(x)).  Look up just the small
       correction so its scratch rows retain precision across the tile. #}
    SET LR3 {{cr.tiles}} ;; ADD LR3 LR3 LR3 ;; INC LR3 16 ;;
    {{split('LR3',f)}} DEC LR3 2 ;;
    {% for i in range(2) %}
    {{ld('LR3')}} {{vec('ADD.FIRST' if loop.first else 'ADD')}} INC LR3 1 ;;
    {% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{f}} {{q}} ; ACC.MAX ;;
    {{split('LR3',f)}} DEC LR3 4 ;;
    {% for i in range(4) %}
    {{ld('LR3')}} {{vec('ADD.FIRST' if loop.first else ('ADD' if i < 2 else 'SUB'))}}
    {% if i >= 2 %}{{vec('SUB')}}{% endif %} INC LR3 1 ;;
    {% endfor %}
    DEC LR3 2 ;;
    SET LR5 CR0 ;; INC LR5 3 ;;
    {{ld('LR5',cr.scalars)}} {{vec('MAX')}}
    {# Average evenly spaced sub-bin samples of the symmetric GELU LUT. #}
    INC LR5 1 ;; {{ld('LR5',cr.scalars)}} {{vec('ADD')}}
    INC LR5 1 ;; {{ld('LR5',cr.scalars)}}
    SET LR8 {{cr.tiles}} ;; ADD LR8 LR8 LR8 ;;
    {% for i in range(16) %}
    {% if not loop.first %}{{vec('ADD')}}{% endif %}
    {{store('LR8',f,q,'generic')}} INC LR8 1 ;;
    {% endfor %}
    INC LR5 1 ;; {{ld('LR5',cr.scalars)}} SET LR8 {{cr.tiles}} ;; ADD LR8 LR8 LR8 ;;
    {% for i in range(16) %}
    {{cy('LR8')}} {{vv('ADD.FIRST' if loop.first else 'ADD')}} INC LR8 1 ;;
    {% endfor %}
    {% for i in range(2) %}{{ld('LR3')}} {{vec('ADD')}} INC LR3 1 ;;{% endfor %}
    {% if s0_n % 128 %}
    BEQ LR12 CR1 gelu_tail ;;
    {% endif %}
    {{split('LR10',f)}}
    DEC LR12 1 ; BNE LR12 CR1 tile ;;
    {% if s0_n % 128 %}
    B gelu_done ;;
gelu_tail:
    {{split('LR10',t)}}
gelu_done:
    {% endif %}
    SET LR14 LR9 ;; INC LR14 1 ;;
    SET LR10 CR0 ; SET LR12 {{cr.tiles}} ;;
    {% macro sum(first=false) %}
    {% for p in range(2) %}
    {{ld('LR10')}}
    MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM{% if first and loop.first %}.FIRST{% endif %} LR0 {{f}} ; INC LR10 1 ;;
    {% endfor %}
    DEC LR12 1 ;;
    {% endmacro %}
    {{sum(true)}} BEQ LR12 CR0 summed ;;
sum_more:
    {{sum()}} BNE LR12 CR0 sum_more ;;
summed:
    SET LR9 LR10 ;;
    {{split('LR9',s)}} DEC LR9 2 ;;
    {{cy('LR9')}} INC LR9 1 ;;
    SET LR4 CR0 ;; INC LR4 128 ;;
    {{cy('LR9','LR4')}} DEC LR9 1 ; SET LR5 CR0 ;;
    {% for i in range(2) %}
    {{ld('LR5',cr.scalars)}} {{vv('ADD.FIRST' if loop.first else 'ADD','LR0',s)}} {{vv('ADD','LR4',s)}} INC LR5 1 ;;
    {% endfor %}
    {{split('LR9',s)}}
    SET LR10 CR0 ; SET LR12 {{cr.tiles}} ; SET LR8 LR9 ;;
center:
    {% for p in range(2) %}
    {{ld('LR10')}} {{vec('ADD.FIRST' if loop.first else 'ADD')}} INC LR10 1 ;;
    {% endfor %}
    SET LR9 {{cr.tiles}} ;; ADD LR9 LR9 LR9 ;;
    {% for i in range(2) %}
    {{ld('LR9')}} MULT.EE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR9 1 ;;
    {% endfor %}
    {% if s0_n % 128 %}BEQ LR12 CR1 center_tail ;;{% endif %}
    {{split('LR8',f)}} DEC LR12 1 ; BNE LR12 CR1 center ;;
    {% if s0_n % 128 %}
    B centered ;;
center_tail:
    {{split('LR8',t)}}
centered:
    {% endif %}
    SET LR8 LR9 ; SET LR12 {{cr.tiles}} ;;
    {% macro squares(first=false) %}
    {{cy('LR8')}} INC LR8 1 ;;
    MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{f}} ;;
    {{ld('LR8')}}
    {% for i in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;{% endfor %}
    {{cy('LR8','LR4')}}
    MULT.RC.VS LR4 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; INC LR8 1 ; DEC LR12 1 ;;
    {% endmacro %}
    {{squares(true)}} BEQ LR12 CR0 variance ;;
square_more:
    {{squares()}} BNE LR12 CR0 square_more ;;
variance:
    {{lut(cr.lut_rsqrt)}}
    SET LR5 CR0 ;; INC LR5 2 ;;
    {{ld('LR5',cr.scalars)}} {{vec('ADD',s)}}
    SET LR8 LR9 ; SET LR6 LR9 ;;
    ADD LR6 LR6 LR10 ;;
    {# Keep variance and refine the table's scalar with Newton's formula. #}
    SET LR9 LR6 ;; INC LR9 2 ;;
    {{store('LR9',s,q,'rsqrt')}}
    {{split('LR6',s)}} DEC LR6 2 ;;
    {% macro scalar_product(ptr,op,slot='LR0') %}
    {{ld(ptr)}} {{vv(op,slot,s)}}
    {% endmacro %}
    {{cy('LR9')}}
    MULT.RC.VS LR0 0 LR0 {{s}} {{q}} ; ACC.ADD.FIRST ;;
    SET LR7 LR9 ;; INC LR7 2 ;;
    {{split('LR7',s)}} DEC LR7 2 ;;
    {{cy('LR7')}} INC LR7 1 ;; {{cy('LR7','LR4')}}
    SET LR5 CR0 ;; INC LR5 7 ;;
    {{ld('LR5',cr.scalars)}} {{vec('SUB.FIRST',s)}} {{vec('SUB',s)}}
    SET LR5 LR6 ;;
    {% for i in range(2) %}
    {{scalar_product('LR5','SUB')}} {{vv('SUB','LR4',s)}} INC LR5 1 ;;
    {% endfor %}
    DEC LR7 1 ;; {{split('LR7',s)}} DEC LR7 2 ;;
    {{cy('LR7')}} INC LR7 1 ;; {{cy('LR7','LR4')}}
    {{ld('LR9')}} {{vv('ADD.FIRST','LR0',s)}} {{vv('ADD','LR4',s)}}
    {{split('LR9',s)}} DEC LR9 2 ;;
    SET LR10 CR0 ; SET LR12 {{cr.tiles}} ;;
affine:
    {{cy('LR8')}} INC LR8 1 ;;
    {{cy('LR8','LR4')}} INC LR8 1 ;;
    {% for i in range(2) %}
    {{ld('LR10',cr.affine)}} {{vv('ADD.FIRST' if loop.first else 'ADD')}} {{vv('ADD','LR4')}} INC LR10 1 ;;
    {% endfor %}
    {# Use the consumed pair of centered rows for the intermediate product. #}
    SET LR5 LR8 ;; DEC LR5 2 ;;
    {{split('LR5',f)}} DEC LR5 2 ;;
    {{cy('LR5')}} INC LR5 1 ;;
    {{cy('LR5','LR4')}} SET LR7 LR9 ;;
    {% for i in range(2) %}
    {{ld('LR7')}}
    MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if loop.first else 'ADD'}} ;;
    MULT.RC.VE LR4 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR7 1 ;;
    {% endfor %}
    {% for i in range(2) %}{{ld('LR10',cr.affine)}} {{vec('ADD')}} INC LR10 1 ;;{% endfor %}
    {% if s0_n % 128 %}BEQ LR12 CR1 output_tail ;;{% endif %}
    {{store('LR13',f,oq,act_out0 | default('identity'),cr.out0)}}
    INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR1 affine ;;
    {% if s0_n % 128 %}
    B output_done ;;
output_tail:
    {{store('LR13',t,oq,act_out0 | default('identity'),cr.out0)}} INC LR13 1 ;;
output_done:
    {% endif %}
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
