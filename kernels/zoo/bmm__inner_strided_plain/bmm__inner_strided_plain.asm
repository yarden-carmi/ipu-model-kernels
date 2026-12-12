{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set one = cr.single ~ '.L' %}
{% set centered = cr.single ~ '.H' %}
{% set logits = cr.scratch_formats ~ '.L' %}
{% set expq = cr.scratch_formats ~ '.H' %}
{% set tiles = (s0_n+127)//128 %}
{% set fast = 128 % s0_k == 0 %}
{% set physical = true %}
{% set bt = (in1_d1+127)//128 %}
{% set packed_a = in0_d2 % 128 != 0 %}
{% macro num(reg,n) %}
    SET {{reg}} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if n >= 2**(shift+7) %}{% for i in range(7) %}    ADD {{reg}} {{reg}} {{reg}} ;;
{% endfor %}{% endif %}
{% if (n//2**shift)%128 %}    INC {{reg}} {{(n//2**shift)%128}} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(crlut) %}
    SET LR13 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{crlut}} LR13 {% if i %}; INC LR13 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{full}} {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}}
{%- endmacro %}
{% set bbase = cr.rowbuf if physical else cr.in1 %}
{% macro next_b() %}LD.MULT.CYCLIC LR10 {{bbase}} LR0 ; ADD LR10 LR10 {{cr.tiles}}{% endmacro %}
{% macro logit_store(ds) %}
    ACTIVATE.QUANTIZE identity {{ds}} {{logits}} {{cr.rowbuf}} LR9 ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{cr.rowbuf}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{logits}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ds}} {{centered}} {{cr.rowbuf}} LR13 ; ADD LR13 LR9 {{cr.tiles}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR6 LR2 ; SET LR7 CR0 ;;
head:
{% if physical %}
    SET LR3 LR7 ;;
    {# Unweave keys packed in head-major storage. LR2 counts the original batch's logical keys. #}
    SET LR8 LR2 ; SET LR9 CR0 ; SET LR6 {{cr.tiles}} ;;
    ADD LR6 LR6 {{cr.tiles}} ;;
    ADD LR6 LR6 {{cr.tiles}} ;;
    INC LR6 2 ;;
{{num('LR14',in1_d2//s0_k)}}
key_phase:
    BLT.S LR8 LR14 key_phase_ready ;;
    SUB LR8 LR8 LR14 ; INC LR9 1 ; B key_phase ;;
key_phase_ready:
    SET LR10 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
key_chunk:
    BLT.S LR9 LR13 key_chunk_ready ;;
    SUB LR9 LR9 LR13 ; INC LR10 1 ; B key_chunk ;;
key_chunk_ready:
    SET LR11 CR0 ;;
{{num('LR14',s0_k*bt)}}
key_phase_rows:
    BEQ LR8 CR0 key_phase_done ;;
    ADD LR10 LR10 LR14 ; DEC LR8 1 ; B key_phase_rows ;;
key_phase_done:
    SET LR8 LR10 ; SET LR12 LR9 ; SET LR5 LR6 ;;
{{num('LR13',in1_d2*bt)}}
{{num('LR10',s0_k*bt)}}
key_feature:
    SET LR9 LR12 ; SET LR11 LR8 ;;
{{num('LR14',s0_n)}}
key_tile:
    SET LR7 CR0 ;;
    DEC LR7 128 ;;
key_element:
    LD.MULT R0 LR11 {{cr.in1}} ;;
    MULT.EE LR9 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; AGG.SUM.FIRST LR7 {{one}} ; DEC LR14 1 ; ADD LR11 LR11 LR10 ;;
    BEQ LR14 CR0 key_tail ; INC LR7 1 ;;
    BLT.S LR11 LR13 key_advance ;;
    SUB LR11 LR11 LR13 ; INC.MODP2 LR9 CR1 7 ;;
    BNE LR9 CR0 key_advance ;;
    INC LR11 1 ;;
key_advance:
    BNE LR7 CR0 key_element ;;
key_full:
    ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_in1}}.L {{cr.rowbuf}} LR5 ;;
    INC LR5 1 ;;
    B key_tile ;;
key_tail:
    ACTIVATE.QUANTIZE identity {{tail}} {{cr.qf_in1}}.L {{cr.rowbuf}} LR5 ;;
    INC LR5 1 ;;
{{num('LR10',bt)}}
    ADD LR8 LR8 LR10 ;;
{{num('LR10',s0_k*bt)}}
    {# End when all k feature streams have been emitted. #}
{{num('LR7',tiles*s0_k)}}
    ADD LR7 LR6 LR7 ;;
    BLT.S LR5 LR7 key_feature ;;
    SET LR7 LR3 ;;
{% endif %}
    SET LR8 CR0 ; SET LR5 LR1 ;;
query:
{% if packed_a %}
    SET LR11 LR7 ; SET LR12 LR5 ; SET LR9 CR0 ;;
{{num('LR13',128)}}
a_lane:
    BLT.S LR11 LR13 a_lane_ready ;;
    SUB LR11 LR11 LR13 ; INC LR12 1 ; B a_lane ;;
a_lane_ready:
    SET LR3 LR11 ;;
{% if fast %}    LD.MULT R0 LR12 {{cr.in0}} ;;
{% endif %}
{% elif fast %}    LD.MULT R0 LR5 {{cr.in0}} ; SET LR9 CR0 ;;
{% else %}    SET LR9 CR0 ;;
{% endif %}
tile:
    ADD LR10 LR6 LR9 ; SET LR11 {{'LR3' if packed_a else 'LR7'}} ;;
{% if not fast %}    SET LR12 LR5 ; LD.MULT R0 LR12 {{cr.in0}} ;;
{% endif %}
    LD.MULT.CYCLIC LR10 {{bbase}} LR0 ;;
{% if s0_k == 1 %}
    {{mac(true)}} ;;
{% elif fast %}
    {{mac(true)}} ; {{next_b()}} ;;
{% if s0_k > 2 %}
    SET LR12 {{'LR3' if packed_a else 'LR7'}} ;;
    INC LR12 {{s0_k-3}} ;;
dot:
    {{mac()}} ; {{next_b()}} ; INC LR11 1 ; BLT.S LR11 LR12 dot ;;
{% endif %}
    {{mac()}} ; INC LR11 1 ;;
{% else %}
{{ num('LR14',s0_k-1) }}
    {{mac(true)}} ; {{next_b()}} ;;
advance_feature:
    INC.MODP2 LR11 CR1 7 ; DEC LR14 1 ;;
    BNE LR11 CR0 feature_ready ;;
    INC LR12 1 ; LD.MULT R0 LR12 {{cr.in0}} ;;
feature_ready:
    BEQ LR14 CR0 dot_last ;;
    {{mac()}} ; {{next_b()}} ; B advance_feature ;;
dot_last:
    {{mac()}} ;;
{% endif %}
    INC LR9 1 ;;
    BEQ LR9 {{cr.tiles}} logit_tail ;;
    {{logit_store(full)}}
    INC LR9 1 ; B tile ;;
logit_tail:
    {{logit_store(tail)}}

{# A row-local buffer holds logits, then is reused for their exponentials. #}
{% macro load(extra='',cyclic=false) %}
    {% if cyclic %}LD.MULT.CYCLIC LR10 {{cr.rowbuf}} LR0{% else %}LD.MULT R0 LR10 {{cr.rowbuf}}{% endif %} {{extra}} ;;
{% endmacro %}
{% macro walk(tag,cyclic=false,center_region=false) %}
{% if center_region %}
    SET LR10 {{cr.tiles}} ;;
    ADD LR10 LR10 {{cr.tiles}} ;;
{% else %}
    SET LR10 CR0 ;;
{% endif %}
{% if tiles <= 8 %}
{% for i in range(tiles) %}
    {{load(extra='; INC LR10 1' if i else '',cyclic=cyclic)}}
    {{caller(tail if loop.last else full,loop.first,loop.last)}}
{% endfor %}
{% else %}
    {{load(cyclic=cyclic)}}
    {{caller(full,true,false)}}
    SET LR12 {{cr.tiles}} ;;
{% if center_region %}    ADD LR12 LR12 LR10 ;;
{% endif %}
    DEC LR12 2 ;;
{{tag}}_walk:
    {{load(extra='; INC LR10 1',cyclic=cyclic)}}
    {{caller(full,false,false)}}
    BLT.S LR10 LR12 {{tag}}_walk ;;
    {{load(extra='; INC LR10 1',cyclic=cyclic)}}
    {{caller(tail,false,true)}}
{% endif %}
{% endmacro %}
    SET LR14 {{cr.tiles}} ;;
    ADD LR14 LR14 {{cr.tiles}} ;;
    ADD LR14 LR14 {{cr.tiles}} ;;
{% call(ds,first,last) walk('maximum') %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{logits}} ; AGG.MAX{{'.FIRST' if first else ''}} LR0 {{ds}} {% if last %}; ACTIVATE.QUANTIZE identity {{one}} {{logits}} {{cr.rowbuf}} LR14{% endif %} ;;
{% endcall %}
    LD.MULT R1 LR14 {{cr.rowbuf}} ; SET LR11 CR0 ;;
    INC LR11 128 ;;
{% call(ds,first,last) walk('center') %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{logits}} ; ACC.ADD.FIRST ; ADD LR13 LR10 {{cr.tiles}} ; LD.MULT R0 LR13 {{cr.rowbuf}} ;;
    MULT.EE LR11 CR1 0 LR0 {{ds}} {{logits}} ; ACC.SUB ;;
    ADD LR13 LR13 {{cr.tiles}} ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{centered}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ds}} {{centered}} {{cr.rowbuf}} LR13 ;;
{% endcall %}
    INC LR14 1 ;;
{% call(ds,first,last) walk('centered_max',center_region=true) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{centered}} ; AGG.MAX{{'.FIRST' if first else ''}} LR0 {{ds}} {% if last %}; ACTIVATE.QUANTIZE relu {{one}} {{centered}} {{cr.rowbuf}} LR14{% endif %} ;;
{% endcall %}
    {{lut(cr.lut_exp2)}}
{% call(ds,first,last) walk('exponent') %}
    MULT.VE LR0 {{cr.log2e}} 0 LR0 {{ds}} {{logits}} ; ACC.ADD.FIRST ; SUB LR13 LR14 CR1 ; LD.MULT R1 LR13 {{cr.rowbuf}} ;;
    MULT.EE LR11 {{cr.log2e}} 0 LR0 {{ds}} {{logits}} ; ACC.SUB ; ADD LR13 LR10 {{cr.tiles}} ; LD.MULT R0 LR13 {{cr.rowbuf}} ;;
    MULT.VE LR0 {{cr.log2e}} 0 LR0 {{ds}} {{centered}} ; ACC.ADD ; LD.MULT R1 LR14 {{cr.rowbuf}} ;;
    MULT.EE LR11 {{cr.log2e}} 0 LR0 {{ds}} {{centered}} ; ACC.SUB ;;
    MULT.EE LR11 {{cr.log2e}} 0 LR0 {{ds}} {{centered}} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ds}} {{expq}} {{cr.rowbuf}} LR10 ;;
{% endcall %}
    {{lut(cr.lut_reciprocal)}}
{% call(ds,first,last) walk('sum') %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{expq}} ; AGG.SUM{{'.FIRST' if first else ''}} LR0 {{ds}} {% if last %}; ACTIVATE.QUANTIZE reciprocal {{one}} {{expq}} {{cr.rowbuf}} LR14{% endif %} ;;
{% endcall %}
    LD.MULT R1 LR14 {{cr.rowbuf}} ;;
    DEC LR4 1 ;;
{% call(ds,first,last) walk('normalize',true) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ds}} {{expq}} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
{% endcall %}
{% if physical %}
    INC LR4 1 ; INC LR8 1 ;;
{{num('LR13',s0_k)}}
    ADD LR7 LR7 LR13 ;;
{% if packed_a %}
{{num('LR13',in0_d2)}}
    BLT.S LR7 LR13 query_ready ;;
{{num('LR13',(in0_d2+127)//128)}}
    SET LR7 CR0 ; ADD LR5 LR5 LR13 ;;
{% else %}
query_wrap:
{{num('LR13',128)}}
    BLT.S LR7 LR13 query_ready ;;
    SUB LR7 LR7 LR13 ; INC LR5 1 ; B query_wrap ;;
{% endif %}
query_ready:
{% else %}
    INC LR4 1 ; INC LR8 1 ; ADD LR5 LR5 {{cr.single}}.H ;;
{% endif %}
{{num('LR13',s0_m)}}
    BLT.S LR8 LR13 query ;;

{% if physical %}
    SET LR1 LR5 ;;
{{num('LR13',s0_n)}}
    ADD LR2 LR2 LR13 ;;
{% else %}
{{num('LR13',s0_k)}}
    ADD LR3 LR3 LR13 ; ADD LR7 LR7 LR13 ;;
{{num('LR13',s0_k*tiles)}}
    ADD LR6 LR6 LR13 ;;
{{num('LR13',128)}}
head_wrap:
    BLT.S LR7 LR13 head_ready ;;
    SUB LR7 LR7 LR13 ; INC LR1 1 ; B head_wrap ;;
head_ready:
{% endif %}
{% if physical %}
{{num('LR13',out0_d1*s0_n)}}
    BLT.S LR2 LR13 head ;;
{% else %}
{{num('LR13',out0_d1*s0_k)}}
    BLT.S LR3 LR13 head ;;
{% endif %}
    INC LR15 1 ;;
{{num('LR13',out0_d0)}}
    BGE.S LR15 LR13 done ;;
{{num('LR13',(in0_d1*((in0_d2+127)//128) if in0_d0>1 else 0)-(out0_d1*s0_k)//128 if in0_d0>1 else (out0_d1*s0_k)//128)}}
    {{'ADD' if in0_d0>1 else 'SUB'}} LR1 LR1 LR13 ;;
{{num('LR13',(in1_d2*tiles if in1_d0>1 else 0))}}
    ADD LR2 LR2 LR13 ; B batch ;;
done:
    HALT ;;
