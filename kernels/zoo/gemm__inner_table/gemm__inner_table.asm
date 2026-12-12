{% set tiles = (s1_channels+127)//128 %}
{% set chunks = (s0_k+127)//128 %}
{% set tail_k = (s0_k-1)%128+1 %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set one = cr.norm ~ '.H' %}
{% set q = cr.norm ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
    {% if n <= 128 %}
        {% if n %}INC {{r}} {{n}} ;;{% endif %}
    {% else %}
    {% for bit in range(n.bit_length()-1,-1,-1) %}
        {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
        {% if n//2**bit%2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}
{% macro lut(base) %}
    SET LR1 CR0 ;;
    {% for i in range(5) %}
        LD.LUT {{i}} {{base}} LR1{% if not loop.first %} ; INC LR1 1{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro tap(src,fmt=iq,op='ADD') -%}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro vec(op='ADD',fmt=q) -%}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro broadcast(op='ADD') -%}
    MULT.EE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.{{op}}
{%- endmacro %}
{% macro gemm_chunk(label,count) %}
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR8 CR0 ;;
{{label}}:
    {% for i in range(2) %}
        {{tap('LR5' if loop.last and count > 1 else 'LR8')}} ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.coeff}} LR0
        {% if loop.last and count > 1 %} ; SET LR5 LR8 ; INC LR8 1 ; BLT.S LR8 LR7 {{label}}{% endif %} ;;
    {% endfor %}
    {% if count > 1 %}
        {% for i in range(2) %}
            {{tap('LR8')}} ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.coeff}} LR0 ;;
        {% endfor %}
    {% endif %}
    INC LR9 1 ;;
{% endmacro %}
{# Keep high and residual digits of a live accumulator, starting at LR2. #}
{% macro split(ds=one,count=2) %}
    ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR2 ;;
    {% for i in range(count-1) %}
        LD.MULT R0 LR2 {{cr.tmp}} ;;
        {{vec('SUB')}} ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR2 ;;
    {% endfor %}
{% endmacro %}
{% macro mean(ds,first) %}
    LD.MULT R0 LR3 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM{{'.FIRST' if first else ''}} LR0 {{ds}} ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR3 1 ;;
{% endmacro %}
{% macro gelu(ds,tag) %}
    {# GELU(x) = relu(x) + GELU(-abs(x)). The table samples only the
       small correction, so its store scale is not set by the linear term. #}
    {{number('LR2',9)}}
    {{split(ds,3)}}
    {{number('LR2',9)}}
    LD.MULT R0 LR2 {{cr.tmp}} ;;
    {% for i in range(3) %}
        {{vec('ADD.FIRST' if loop.first else 'ADD')}}{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{full}} {{q}} ; ACC.MAX ;;
    {{number('LR2',12)}}
    {{split(ds,3)}}
    {{number('LR2',9)}}
    LD.MULT R0 LR2 {{cr.tmp}} ;;
    {% for i in range(6) %}
        {{vec('ADD.FIRST' if loop.first else ('ADD' if i < 3 else 'SUB'))}}{% if i < 3 %} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}}{% endif %} ;;
        {% if i>=3 %}{{vec('SUB')}}{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}}{% endif %} ;;{% endif %}
    {% endfor %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR1 8 ; INC LR2 16 ; INC LR3 46 ; LD.MULT R0 LR1 {{cr.scalars}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.MAX ; DEC LR1 3 ; LD.MULT R0 LR1 {{cr.scalars}} ;;
    {{vec()}} ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.tmp}} LR2 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.scalars}} ;;
{{tag}}_samples:
    {{vec()}} ; INC LR2 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.tmp}} LR2 ; BLT.S LR2 LR3 {{tag}}_samples ;;
    SET LR2 CR0 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.scalars}} LR0 ;;
    INC LR2 16 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
{{tag}}_average:
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ; BLT.S LR2 LR3 {{tag}}_average ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
    {{number('LR2',12)}}
    LD.MULT R0 LR2 {{cr.tmp}} ;;
    {% for i in range(3) %}
        {{vec()}}{% if not loop.last %} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    SET LR2 LR11 ;;
    {{split(ds)}}
{% endmacro %}
{% macro center(ds) %}
    LD.MULT R0 LR3 {{cr.tmp}} ; SET LR2 CR0 ;;
    {{vec('ADD.FIRST')}} ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.tmp}} ;;
    {{vec()}} ; INC LR3 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
    {% for i in range(2) %}
        {{broadcast('SUB')}}{% if loop.first %} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}}{% else %} ; SET LR2 LR4{% endif %} ;;
    {% endfor %}
    {{split(ds)}}
    INC LR4 2 ;;
{% endmacro %}
{% macro variance(ds,first) %}
    LD.MULT.CYCLIC LR4 {{cr.tmp}} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ds}} {{q}} ; AGG.SUM{{'.FIRST' if first else ''}} LR0 {{ds}} ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.tmp}} ;;
    {% for i in range(2) %}
        MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}}{% if loop.last %} ; LD.MULT.CYCLIC LR4 {{cr.tmp}} LR0{% endif %} ;;
    {% endfor %}
    MULT.RC.VS LR0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR4 1 ;;
{% endmacro %}
{# Multiply a sum in lane zero by the folded reciprocal of the channel count. #}
{% macro average() %}
    SET LR2 CR0 ;;
    {{split(one,3)}}
    SET LR5 CR0 ;;
    {% for i in range(3) %}
        LD.MULT.CYCLIC LR5 {{cr.scalars}} LR0 ; SET LR2 CR0 ;;
        {% for j in range(3) %}
            LD.MULT R0 LR2 {{cr.tmp}} ;;
            {{tap('LR0',q,'ADD.FIRST' if i==0 and j==0 else 'ADD')}} ; INC LR2 1{% if loop.last %} ; INC LR5 1{% endif %} ;;
        {% endfor %}
    {% endfor %}
{% endmacro %}
{# Product of scalars saved in lane zero; coefficients needn't be broadcast in memory. #}
{% macro scalar_product(a,na,b,nb,op='ADD',first=true) %}
    {{number('LR5',a)}}
    {% for i in range(na) %}
        LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ; SET LR2 CR0 ;;
        INC LR2 {{b}} ;;
        {% for j in range(nb) %}
            LD.MULT R0 LR2 {{cr.tmp}} ;;
            {{tap('LR0',q,op ~ ('.FIRST' if i == 0 and j == 0 and first else ''))}} ; INC LR2 1{% if loop.last %} ; INC LR5 1{% endif %} ;;
        {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro newton(nx) %}
    {# Rows 3:5 hold v/2 and 5:7 hold the current inverse-square-root. #}
    {{scalar_product(5,nx,5,nx)}}
    {{number('LR2',7)}}
    {{split()}}
    SET LR2 CR0 ;;
    INC LR2 4 ; LD.MULT R0 LR2 {{cr.scalars}} ;;
    {{vec('ADD.FIRST')}} ;;
    {{scalar_product(3,2,7,2,'SUB',false)}}
    {{number('LR2',7)}}
    {{split()}}
    {{scalar_product(5,nx,7,2)}}
    {{number('LR2',5)}}
    {{split()}}
{% endmacro %}
{% macro affine(ds) %}
    {# Form gamma * rsqrt, then multiply both digits by the centered tile. #}
    {% for i in range(3) %}
        LD.MULT.CYCLIC LR6 {{cr.affine}} LR0 ; SET LR2 CR0 ;;
        INC LR2 5 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
        {{tap('LR0',q,'ADD.FIRST' if loop.first else 'ADD')}} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
        {{tap('LR0',q)}} ; INC LR6 1 ;;
    {% endfor %}
    {{number('LR2',7)}}
    {{split(full)}}
    {% for i in range(2) %}
        LD.MULT.CYCLIC LR4 {{cr.tmp}} LR0 ; SET LR2 CR0 ;;
        INC LR2 7 ; LD.MULT R0 LR2 {{cr.tmp}} ;;
        {% for j in range(2) %}
            MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.ADD{{'.FIRST' if i==0 and j==0 else ''}}
            {% if loop.first %} ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.tmp}}{% else %} ; INC LR4 1{% endif %} ;;
        {% endfor %}
    {% endfor %}
    {% for i in range(3) %}
        LD.MULT R0 LR6 {{cr.affine}} ;;
        {{vec()}} ; INC LR6 1{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR14{% endif %} ;;
    {% endfor %}
    INC LR14 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{cr.rows}} ;;
row:
    {{lut(cr.lut)}}
    SET LR12 CR0 ; SET LR11 CR0 ;;
    INC LR11 48 ;;
    {{number('LR10',48+2*tiles-2)}}
    SET LR6 LR10 ;;
tile:
    LD.MULT R0 LR12 {{cr.coeff}} ; SET LR9 LR13 ;;
    {{vec('ADD.FIRST',iq)}} ; LD.MULT R0 LR12 {{cr.coeff}} ; INC LR12 1 ;;
    {{vec('ADD',iq)}} ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.coeff}} LR0 ;;
    {% set full_chunks = s0_k//128 %}
    {% if full_chunks > 0 %}
        {{number('LR7',126)}}
        {{number('LR10',full_chunks)}}
gemm_chunks:
        {{gemm_chunk('full_tap',128)}}
        DEC LR10 1 ; BNE LR10 CR1 gemm_chunks ;;
    {% endif %}
    {% if s0_k % 128 %}
        {% if tail_k > 1 %}{{number('LR7',tail_k-2)}}{% endif %}
        {{gemm_chunk('tail_tap',tail_k)}}
    {% endif %}
    INC LR12 1 ;;
    {% if tiles > 1 %}
        BEQ LR11 LR6 gemm_tail ;;
        {{gelu(full,'full')}}
        INC LR11 2 ; B tile ;;
    {% endif %}
gemm_tail:
    {{gelu(tail,'tail')}}
    SET LR13 LR9 ;;

    {{number('LR3',48)}}
    {% if tiles > 1 %}
        {{mean(full,true)}}
        {% if tiles > 2 %}
mean_full:
            {{mean(full,false)}}
            BLT.S LR3 LR6 mean_full ;;
        {% endif %}
    {% endif %}
    {{mean(tail,tiles==1)}}
    {{average()}}
    SET LR2 CR0 ;;
    {{split()}}

    {{number('LR3',48)}}
    {{number('LR4',48+2*tiles)}}
    {% if tiles > 1 %}
center_full:
        {{center(full)}}
        BLT.S LR3 LR6 center_full ;;
    {% endif %}
    {{center(tail)}}

    {{number('LR4',48+2*tiles)}}
    {{number('LR6',48+4*tiles-2)}}
    {% if tiles > 1 %}
        {{variance(full,true)}}
        {% if tiles > 2 %}
variance_full:
            {{variance(full,false)}}
            BLT.S LR4 LR6 variance_full ;;
        {% endif %}
    {% endif %}
    {{variance(tail,tiles==1)}}
    {{average()}}
    LD.MULT R0 LR5 {{cr.scalars}} ;;
    {{vec()}} ;;
    {{lut(cr.lut_rsqrt)}}
    SET LR2 CR0 ;;
    INC LR2 5 ; ACTIVATE.QUANTIZE rsqrt {{one}} {{q}} {{cr.tmp}} LR2 ;;
    SET LR2 CR0 ;;
    {{split()}}
    SET LR2 CR0 ;;
    {% for i in range(2) %}
        LD.MULT R0 LR2 {{cr.tmp}} ;;
        MULT.EE LR0 {{cr.half}} 0 LR0 {{full}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR2 1 ;;
    {% endfor %}
    INC LR2 1 ;;
    {{split()}}
    {{newton(1)}}
    {{newton(2)}}

    SET LR6 CR0 ;;
    {{number('LR4',48+2*tiles)}}
    {{number('LR3',48+4*tiles-2)}}
    {% if tiles > 1 %}
affine_full:
        {{affine(full)}}
        BLT.S LR4 LR3 affine_full ;;
    {% endif %}
    {{affine(tail)}}
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
