{% set tiles = (s0_n + 127) // 128 %}
{% set full = cr.width ~ '.L' %}
{% set tail = cr.width ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set slots = ['LR0', 'LR4', 'LR5'] %}
{% set scal = 3 * tiles %}
{% set aligned = s0_k % in0_d3 == 0 %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro vec(op,fmt=q,src='CR1',ds=full) %}
    MULT.VE LR0 {{src}} 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro st(ptr,ds=full,fmt=q,act='identity') %}
    ACTIVATE.QUANTIZE {{act}} {{ds}} {{fmt}} {{cr.tmp}} {{ptr}}
{%- endmacro %}
{# Leave ptr at the last piece. All residuals are taken from the live FP32 accumulator. #}
{% macro encode(ptr,count,ds=full) %}
    {{st(ptr,ds)}} ;;
    {% for i in range(count-1) %}
    LD.MULT R0 {{ptr}} {{cr.tmp}} ;;
    {{vec('SUB',ds=ds)}} ; INC {{ptr}} 1 ; {{st(ptr,ds)}} ;;
    {% endfor %}
{% endmacro %}
{% macro mac(prefetch=true) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if prefetch %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0{% endif %}
{%- endmacro %}
{% macro advance_chunk() %}
    INC LR2 1 ;;
{% endmacro %}
{% macro reduce_tile(square,ds) %}
    {% if square %}
    {% for i in range(3) %}
    LD.MULT.CYCLIC LR1 {{cr.tmp}} {{slots[i]}} ;;
    INC LR1 1 ;;
    {% endfor %}
    DEC LR1 3 ;;
    {% for j in range(3) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {% for i in range(3) %}
    MULT.RC.VV {{slots[i]}} R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} {% if loop.last %}; INC LR1 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% else %}
    {% for i in range(3) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR1 1 ;;
    {% endfor %}
    {% endif %}
{% endmacro %}
{% macro reduce(label,square) %}
    SET LR1 CR0 ; {{vec('ADD.FIRST',src='CR0')}} ;;
    {% if tiles > 1 %}
    {% if tiles <= 2 %}
    {% for i in range(tiles-1) %}{{reduce_tile(square,full)}}{% endfor %}
    {% else %}
    SET LR2 LR11 ;;
    DEC LR2 1 ;;
{{label}}:
    {{reduce_tile(square,full)}}
    DEC LR2 1 ;; BNE LR2 CR0 {{label}} ;;
    {% endif %}
    {% endif %}
    {{reduce_tile(square,tail)}}
{% endmacro %}
{% macro avg() %}
    SET LR7 LR8 ; {{encode('LR7',3)}}
    SET LR3 LR10 ;;
    {% for i in range(3) %}
    LD.MULT.CYCLIC LR3 {{cr.coeff}} LR0 ; SET LR7 LR8 ;;
    {% for j in range(3) %}
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %} ; INC LR7 1 {% if loop.last %}; INC LR3 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro offset(r,n) %}
    SET {{r}} LR8 ;;
    {% if n %}INC {{r}} {{n}} ;;{% endif %}
{% endmacro %}
{# Product of two multi-piece scalar rows; stays replicated across lanes. #}
{% macro product(a,na,b,nb) %}
    {{offset('LR7',a)}}
    {% for slot in slots[:na] %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} {{slot}} ;;
    {% if not loop.last %}INC LR7 1 ;;{% endif %}
    {% endfor %}
    {{offset('LR7',b)}}
    {% for j in range(nb) %}
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    {% for i in range(na) %}
    MULT.RC.VV {{slots[i]}} R0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if loop.last %} ; INC LR7 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro newton(n) %}
    {{product(3,n,3,n)}}
    {{offset('LR7',6)}} {{encode('LR7',2)}}
    {{product(0,3,6,2)}}
    {{offset('LR7',8)}} {{encode('LR7',2)}}
    SET LR3 LR10 ;; INC LR3 4 ;; LD.MULT R0 LR3 {{cr.coeff}} ;;
    SET LR7 LR8 ;; INC LR7 8 ;; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.SUB.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; ACC.SUB ;;
    {{vec('ADD')}} ;; {{vec('ADD')}} ;; {{vec('ADD')}} ;;
    {{offset('LR7',10)}} {{encode('LR7',2)}}
    {{product(3,n,10,2)}}
    {{offset('LR7',3)}} {{encode('LR7',2)}}
{% endmacro %}

    SET LR0 CR0 ;;
    {% for i in range(5) %}
    {% if i %}INC LR7 1 ;{% endif %} LD.LUT {{i}} CR0 LR7 ;;
    {% endfor %}
    SET LR10 CR0 ;;
    {{number('LR11',tiles)}}
    SET LR12 CR0 ; SET LR14 CR0 ;;
row:
    SET LR1 CR0 ; SET LR7 LR11 ; SET LR9 CR0 ;;
    SET LR8 LR14 ;;
    {# All output tiles share the same K traversal. Initialize its bounds once. #}
    {{number('LR13',s0_k // in0_d3 if aligned else s0_k)}}
    {{number('LR6',(in0_d3-2 if in0_d3>1 else 0) if aligned else in0_d3-1)}}
tile:
    LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ; SET LR2 LR12 ; SET LR4 LR13 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.w}} LR0 ;;
    {% if not aligned %}SET LR3 LR10 ;;{% endif %}
chunk:
    LD.MULT R0 LR2 {{cr.in0}} {% if aligned %}; SET LR3 CR0{% endif %} ;;
    {% if aligned %}
    {% if in0_d3 > 1 %}
    DEC LR3 1 ;;
scalar:
    {{mac()}} ; INC LR3 1 ; BLT.S LR3 LR6 scalar ;;
    {% endif %}
    {% if in0_d3 == 1 %}{{mac()}} ; DEC LR4 1 ;;{% else %}DEC LR4 1 ;;{% endif %}
    {{advance_chunk()}}
    BNE LR4 CR0 chunk ;;
    {% else %}
    DEC LR3 1 ;;
scalar:
    {{mac()}} ; INC LR3 1 ; DEC LR4 1 ;;
    BEQ LR3 LR6 chunk_end ;;
    BNE LR4 CR0 scalar ;;
    B tile_complete ;;
chunk_end:
    {{advance_chunk()}}
    SET LR3 CR0 ;;
    BNE LR4 CR0 chunk ;;
    DEC LR3 1 ;;
tile_complete:
    {% endif %}
    LD.MULT R0 LR8 {{cr.in1}} ;;
    {{vec('ADD',qr)}} ; INC LR8 1 ;;
    {{encode('LR9',3)}}
    INC LR9 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 tile ;;
    {% if not aligned %}SET LR6 LR3 ;; INC LR6 1 ;;{% endif %}
    SET LR12 LR2 ;;

    {# Saved cursor registers are not touched by the row-local reductions. #}
    {{number('LR8',scal)}}
    {{number('LR10',6*tiles)}}
    SET LR4 CR0 ;; INC LR4 128 ;; SET LR5 LR4 ;; INC LR5 128 ;;
    {{reduce('sum_chunks',false)}}
    {{avg()}}
    SET LR7 LR8 ; {{encode('LR7',3)}}

    SET LR1 CR0 ; SET LR2 LR11 ;;
center:
    LD.MULT R0 LR1 {{cr.tmp}} ; SET LR9 LR1 ; SET LR7 LR8 ;;
    {% for i in range(3) %}
    {{vec('ADD.FIRST' if loop.first else 'ADD')}} ; INC LR1 1 {% if not loop.last %}; LD.MULT R0 LR1 {{cr.tmp}}{% else %}; LD.MULT R0 LR7 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    {% for i in range(3) %}
    {{vec('SUB')}} {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    {{encode('LR9',3)}}
    DEC LR2 1 ;; BNE LR2 CR0 center ;;

    {{reduce('var_chunks',true)}}
    {{avg()}}
    SET LR3 LR10 ;; INC LR3 3 ;; LD.MULT R0 LR3 {{cr.coeff}} ;;
    {{vec('ADD')}} ; SET LR7 LR8 ;;
    INC LR7 3 ; {{st('LR7',act='rsqrt')}} ;;
    SET LR7 LR8 ; {{encode('LR7',3)}}
    {{newton(1)}} {{newton(2)}}

    {{offset('LR7',3)}}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR4 ;;
    SET LR1 CR0 ; SET LR2 LR11 ; SET LR3 CR0 ;;
affine:
    {% for i in range(3) %}
    LD.MULT R0 LR3 {{cr.coeff}} ;;
    {% for slot in slots[:2] %}
    MULT.RC.VV {{slot}} R0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}{% if loop.last %} ; INC LR3 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {{offset('LR7',6)}} {{encode('LR7',2)}}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR5 ;;
    SET LR9 LR5 ;; INC LR9 128 ;; DEC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR9 ;;
    {% for i in range(3) %}
    LD.MULT R0 LR1 {{cr.tmp}} ;;
    {% for slot in ['LR9','LR5'] %}
    MULT.RC.VV {{slot}} R0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}{% if loop.last %} ; INC LR1 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% for i in range(3) %}
    LD.MULT R0 LR3 {{cr.coeff}} ;;
    {{vec('ADD')}} ; INC LR3 1 ;;
    {% endfor %}
    DEC LR2 1 ;; BEQ LR2 CR0 output_tail ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{qo}} {{cr.out0}} LR14 ;;
    INC LR14 1 ; B affine ;;
output_tail:
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{qo}} {{cr.out0}} LR14 ;;
    INC LR14 1 ;;
    {% if not aligned %}SET LR10 LR6 ;;{% endif %}
    DEC LR15 1 ;; BNE LR15 CR0 row ;;
    HALT ;;
