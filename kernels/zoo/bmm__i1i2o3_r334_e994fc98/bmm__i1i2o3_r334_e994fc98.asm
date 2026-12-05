{# LR0: zero; LR1/2: A/B head offsets; LR3: B head lane;
   LR4: output cursor; LR5: heads remaining in the storage group. #}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{% endmacro %}
{% macro spill(base, offset) %}
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ base }} {{ offset }}
{% endmacro %}
{% macro output(half, extra='') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ extra }} ;;
{% endmacro %}
{# Construct byte indices independently of tensor shapes. SET has no literal form. #}
{% macro indices(lo, hi, step) %}
    SET {{ lo }} CR0 ; SET {{ hi }} CR0 ;;
{% for byte in range(3,-1,-1) %}
{% if byte != 3 %}
{% for bit in range(8) %}
    ADD {{ lo }} {{ lo }} {{ lo }} ; ADD {{ hi }} {{ hi }} {{ hi }} ;;
{% endfor %}
{% endif %}
    INC {{ lo }} {{ byte*step }} ; INC {{ hi }} {{ (byte+4)*step }} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
group:
    SET LR5 {{ cr.m_heads }}.H ;;
head:
    SET LR15 {{ cr.m_heads }}.L ;;
mtile:
    SET LR6 CR1 ; SET LR7 CR0 ;;
    BNE LR15 LR6 vector_tile ;;
    INC LR7 64 ;;
    BNE LR7 {{ cr.reduce }}.L vector_tile ;;
    BEQ LR3 CR0 thin_tile ;;
    BEQ LR3 LR7 thin_tile ;;

vector_tile:
    SET LR10 CR0 ; SET LR11 LR2 ; SET LR6 CR0 ;;
    INC LR6 64 ; ADD LR7 LR3 {{ cr.reduce }}.L ;;
    BNE LR6 {{ cr.reduce }}.L column_generic ;;
    INC LR6 64 ;;
    BLT.S LR6 LR7 column_generic ;;

{# Stream the next A row in the same word as the current product. #}
column_fast:
    LD.MULT R0 LR11 {{ cr.in1 }} ; SET LR7 LR1 ; SET LR8 LR3 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR9 62 ;;
    {{ mac(true) }} ; ADD LR7 LR7 {{ cr.reduce }}.H ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
reduce_fast:
    {{ mac() }} ; ADD LR7 LR7 {{ cr.reduce }}.H ; INC LR8 1 ; DEC LR9 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; BNE LR9 CR1 reduce_fast ;;
    {{ mac() }} ; INC LR8 1 ; {{ spill(cr.tmp, 'LR10') }} ; BEQ LR10 {{ cr.columns }}.L transpose ;;
    INC LR10 1 ; ADD LR11 LR11 {{ cr.columns }}.H ; B column_fast ;;

{% macro generic(first=false) %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR9 1 ;;
    {{ mac(first) }} ; ADD LR7 LR7 {{ cr.reduce }}.H ; BEQ LR9 CR0 generic_done ;;
    INC.MODP2 LR8 CR1 7 ;;
    BNE LR8 CR0 generic_reduce ;;
    B generic_reload ;;
{% endmacro %}
column_generic:
    SET LR7 LR1 ; SET LR8 LR3 ; SET LR9 {{ cr.reduce }}.L ;;
    SET LR12 CR0 ; SET LR14 LR11 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    {{ generic(true) }}
generic_reduce:
    {{ generic() }}
    B generic_reduce ;;
generic_reload:
    INC LR14 1 ; LD.MULT R0 LR14 {{ cr.in1 }} ; B generic_reduce ;;
generic_done:
    {{ spill(cr.tmp, 'LR10') }} ; BEQ LR10 {{ cr.columns }}.L transpose ;;
    INC LR10 1 ; ADD LR11 LR11 {{ cr.columns }}.H ; B column_generic ;;

{# Transpose the product, not the inputs. Pass 1 packs each 8 x 16
   rectangle into one scratch row, in column order. #}
transpose:
    INC LR10 1 ; {{ spill(cr.tmp, 'LR10') }} ;;
    {{ indices('LR12','LR13',1) }}
    SET LR6 LR12 ; SET LR7 LR13 ; SET LR11 CR0 ;;
    SET LR14 CR0 ;;
pack_group:
    SET LR10 CR0 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
pack_block:
    SET LR8 LR12 ; SET LR9 LR13 ;;
{% for i in range(16) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ; {% if i %}ADDBI LRD8 8 ;{% endif %} INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ; BEQ LR10 {{ cr.columns }}.L pack_last ;;
{% endfor %}
    INC LR11 1 ; {{ spill(cr.blocks, 'LR11') }} ; B pack_block ;;
pack_last:
    INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.blocks }} LR11 ; INC LR14 1 ; ADDBI LRD6 8 ;;
    SET LR10 CR0 ;;
    INC LR10 16 ;;
    BLT.S LR14 LR10 pack_group ;;
    INC LR11 1 ; {{ spill(cr.blocks, 'LR11') }} ;;

{# Pass 2 gathers two groups of eight columns from each packed row. #}
    SET LR8 LR12 ; SET LR9 LR13 ;;
    {{ indices('LR6','LR7',8) }}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
unpack_row:
    ADD LR10 LR11 CR1 ; LD.MULT R0 LR10 {{ cr.blocks }} ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
unpack_chunk:
{% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ; {% if i %}ADDBI LRD8 8 ; ADDBI LRD6 -64 ;{% endif %} INC LR13 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ; ADDBI LRD6 64 ; ADDBI LRD8 8 ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.blocks }} ; BGE.S LR13 {{ cr.columns }}.L unpack_last_{{ i }} ;;
{% endfor %}
    {{ output('L') }}
    ADDBI LRD6 -64 ; ADDBI LRD8 -120 ; INC LR4 1 ;;
    B unpack_chunk ;;
{% for i in range(8) %}
unpack_last_{{ i }}:
    {{ output('H', '; ADDBI LRD6 -64 ; ADDBI LRD8 -' ~ (i*16+8) ~ ' ; B unpack_done') }}
{% endfor %}
unpack_done:
    INC LR4 1 ; INC LR14 1 ; INC.MODP2 LR12 CR1 3 ;;
    BEQ LR14 {{ cr.m_heads }}.L next_head ;;
    BEQ LR14 LR15 next_head ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BEQ LR14 LR13 next_mtile ;;
    BNE LR12 CR0 unpack_same ;;
    DEC LR10 1 ;;
    SET LR11 LR10 ; ADDBI LRD6 -7 ; B unpack_row ;;
unpack_same:
    ADDBI LRD6 1 ; B unpack_row ;;
next_mtile:
    DEC LR15 128 ; INC LR1 1 ; B mtile ;;

{# A one-row remainder uses dots. Pack its 64 coefficients into four
   interleaved vectors, retaining independent row scales for each group. #}
thin_tile:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 4 ; SET LR6 LR1 ;;
thin_pack:
    SET LR7 LR6 ; SET LR8 LR3 ; SET LR9 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 LR10 ; INC LR9 15 ;;
    ADD LR13 LR7 {{ cr.reduce }}.H ;;
    ADD LR13 LR13 {{ cr.reduce }}.H ;;
    ADD LR13 LR13 {{ cr.reduce }}.H ;;
thin_gather:
    MULT.EE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; SET LR7 LR13 ; ADD LR13 LR13 {{ cr.reduce }}.H ; LD.MULT R0 LR13 {{ cr.in0 }} ; DEC LR9 1 ; BEQ LR9 CR1 thin_gather_last ;;
    ADD LR13 LR13 {{ cr.reduce }}.H ; INC LR8 4 ;;
    ADD LR13 LR13 {{ cr.reduce }}.H ;;
    ADD LR13 LR13 {{ cr.reduce }}.H ; B thin_gather ;;
thin_gather_last:
    MULT.EE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR8 4 ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.blocks }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.blocks }} LR11 ; ADD LR6 LR6 {{ cr.reduce }}.H ;;
    INC LR10 1 ; INC LR11 128 ;;
    BLT.S LR10 LR12 thin_pack ;;

    SET LR6 LR2 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ; INC LR11 128 ;;
    INC LR9 128 ;;
    INC LR9 128 ;;
    SET LR13 CR0 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    INC LR13 127 ;;
thin_dot:
{% for i in range(4) %}
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if i == 0 else '' }} LR8 {{ cr.ds }}.L ; INC.MODP2 LR9 LR11 9 ;;
{% endfor %}
    BEQ LR7 {{ cr.columns }}.L thin_last ;;
    ADD LR6 LR6 {{ cr.columns }}.H ; LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR7 1 ; INC.MODP2 LR8 CR1 7 ; BEQ LR8 LR13 thin_store ;;
    B thin_dot ;;
thin_store:
    {{ output('L') }}
    INC LR4 1 ; B thin_dot ;;
thin_last:
    {{ output('H') }}
    INC LR4 1 ;;

next_head:
    BEQ LR4 {{ cr.output_rows }} done ;;
    SET LR6 {{ cr.reduce }}.L ; ADD LR3 LR3 {{ cr.reduce }}.L ;;
head_a_advance:
    ADD LR1 LR1 {{ cr.reduce }}.H ; DEC LR6 1 ; BNE LR6 CR1 head_a_advance ;;
    SET LR6 {{ cr.m_heads }}.L ; SET LR7 CR0 ;;
    INC LR7 128 ;;
head_a_rewind:
    BGE.S LR7 LR6 head_a_ready ;;
    DEC LR6 128 ; DEC LR1 1 ; B head_a_rewind ;;
head_a_ready:
    SET LR6 CR0 ; DEC LR5 1 ;;
    INC LR6 128 ;;
normalize:
    BLT.S LR3 LR6 head_ready ;;
    DEC LR3 128 ; INC LR2 1 ; B normalize ;;
head_ready:
    BNE LR5 CR0 head ;;
    SET LR3 CR0 ; ADD LR2 LR2 {{ cr.b_jump }} ; B group ;;
done:
    HALT ;;
