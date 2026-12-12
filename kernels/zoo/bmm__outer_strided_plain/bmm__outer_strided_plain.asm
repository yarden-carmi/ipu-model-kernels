{# Gather a query's K vector from the handed M-lane plane, then use the
   seed's batched dot / output-tile loops on packed RHS token rows. #}
{% macro gather(count, tag, step) %}
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ;;
    DEC LR8 1 ;
    {% if count > 3 %}INC LR9 {{count-3}} ;{% elif count == 2 %}DEC LR9 1 ;{% endif %} ;;
{% if count > 1 %}
gather_{{tag}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.dsout}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.dotds}}.H ; INC LR8 1 ; ADD LR7 LR7 {{cr.tiles}} ; LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR8 LR9 gather_{{tag}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.dsout}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.dotds}}.H ; INC LR8 1 ; INC LR3 1 ; ADD LR7 LR7 {{cr.tiles}} ; ACTIVATE.QUANTIZE identity {{step}} {{cr.qf_in0}}.L {{cr.query}} LR3 ;;
{% endmacro %}
{% macro dot(first, ds) -%}
    MULT.RC.VV LR6 R0 0 LR0 {{ds}} {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR8 {{ds}}
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dsout}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR12
{%- endmacro %}
{% macro group(count, carry=false, branch='', half='') %}
{% for slot in range(count) %}
    {{dot(true, cr.dotds ~ '.L')}} ; INC LR8 1 ; {{'SET LR6 CR0' if slot == 0 else 'INC LR6 ' ~ k}}
    {% if loop.last and carry %}; ADD LR5 LR5 {{cr.rhs_rows}} ; LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 {{branch}}{% endif %}
    {% if loop.last and half %}; INC LR12 1 ; {{store(half)}}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro output_tile(count, tag, half) %}
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 ;;
    DEC LR8 1 {% if count > pack * 2 %}; INC LR9 {{(count-1)//pack*pack-2}}{% endif %} ;;
{% if count > pack %}
{% if count > 2*pack %}
packed_{{tag}}:
    {{group(pack, true, '; BLT.S LR8 LR9 packed_' ~ tag)}}
{% else %}
    {{group(pack, true)}}
{% endif %}
{% endif %}
    {{group((count-1)%pack+1, half=half)}}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ; SET LR11 LR15 ; SET LR6 {{cr.agroups}} ;;
    SET LR12 LR14 ;;
transpose:
    SET LR7 LR5 ;;
{% if k > 128 %}
    SET LR10 {{cr.rhs_rows}} ;;
    {% if k % 128 %}DEC LR10 1 ;;{% endif %}
transpose_full:
    {{gather(128, 'full', cr.dsout ~ '.L')}}
    DEC LR10 1 ; BNE LR10 CR1 transpose_full ;;
{% endif %}
{% if k % 128 or k == 128 %}
    {{gather((k-1)%128+1, 'tail', cr.dotds ~ '.L')}}
{% endif %}
    SET LR5 LR7 ; DEC LR6 1 ; BNE LR6 CR1 query_done ;;
    INC.MODP2 LR4 CR1 7 ;;
    BNE LR4 CR0 reset_group ;;
    INC LR1 1 ;;
reset_group:
    SET LR5 LR1 ; SET LR6 {{cr.agroups}} ;;
query_done:
    DEC LR11 1 ; BNE LR11 CR1 transpose ;;
    SET LR11 LR15 ; DEC LR12 1 ; BNE LR12 CR1 transpose ;;
transpose_done:
    SET LR3 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
{% if k > 128 %}
    SET LR13 CR0 ;;
    INC LR13 127 ;;
{% endif %}
batch:
    SET LR11 LR15 ;;
row:
    SET LR5 LR2 ; SET LR4 LR13 ;;
{% if k <= 128 %}
    LD.MULT R0 LR3 {{cr.query}} ;;
{% if n > 128 %}
tile_full:
    {{output_tile(128, 'full', 'L')}}
    ADD LR5 LR5 {{cr.rhs_rows}} ; DEC LR4 1 ; BNE LR4 CR1 tile_full ;;
{% endif %}
    {{output_tile((n-1)%128+1, 'tail', 'H')}}
    DEC LR11 1 ;;
{% else %}
    SET LR4 {{cr.n}} ;;
tile:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
packed:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 ;;
    SET LR7 LR3 ; SET LR9 LR5 ; SET LR10 {{cr.rhs_rows}} ;;
    DEC LR10 1 ; LD.MULT R0 LR7 {{cr.query}} ;;
    {{dot(true, cr.dsout ~ '.L')}} ; INC LR8 1 ; INC LR9 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR9 {{cr.in1}} LR0 ;;
more:
    LD.MULT R0 LR7 {{cr.query}} ; DEC LR10 1 ; BEQ LR10 CR1 last ;;
    {{dot(false, cr.dsout ~ '.L')}} ; INC LR9 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR9 {{cr.in1}} LR0 ; B more ;;
last:
    {{dot(false, cr.dotds ~ '.L')}} ; DEC LR4 1 ; BEQ LR4 CR1 store_tail ;;
    ADD LR5 LR5 {{cr.rhs_rows}} ; BLT.S LR8 LR13 packed ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dsout}}.L {{cr.qf_out0}}.L {{cr.out0}} LR12 ; INC LR12 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dsout}}.H {{cr.qf_out0}}.L {{cr.out0}} LR12 ; INC LR12 1 ; DEC LR11 1 ;;
{% endif %}
    ADD LR3 LR3 {{cr.rhs_rows}} ; BNE LR11 CR0 row ;;
    ADD LR2 LR2 {{cr.bstep}} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
