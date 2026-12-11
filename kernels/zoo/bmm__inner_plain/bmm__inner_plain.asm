{# Each A row supplies 128 successive K scalars. Stream B vectors into
   the cyclic register, loading a second row only for a straddling tile. #}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR13 CR0 ; BNE LR2 CR0 direct_setup ;;
    INC LR15 128 ; SET LR14 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.results }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.results }} ;;
    BGE.S {{ cr.group_rows }}.H LR15 contiguous_group ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.group_rows }}.H ; SET LR4 {{ cr.mh }}.H ;;
head:
    SET LR5 {{ cr.mh }}.L ;;
    BNE {{ cr.k_config }}.H CR0 aligned_head ;;
    ADD LR7 LR3 {{ cr.n }} ;;
    BGT.S LR7 LR15 row ;;
    BGT.S {{ cr.k_config }}.L LR15 row ;;
    SET LR12 CR1 ;;
    INC LR12 2 ;;
    BGT.S {{ cr.k_config }}.L LR12 fast_head ;;
row:
    SET LR6 LR2 ; SET LR7 {{ cr.n }} ;;
tile:
    SET LR8 LR0 ; SET LR9 LR6 ; SET LR10 {{ cr.k_config }}.L ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    SET LR11 LR7 ;;
    BLE.S LR11 LR15 width_ready ;;
    SET LR11 LR15 ;;
width_ready:
    ADD LR11 LR11 LR3 ;;
    BGT.S LR11 LR15 split_chunk ;;

{% macro reduce(tag, split) %}
{{ tag }}_chunk:
    SET LR12 LR10 ; SET LR11 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    INC LR8 1 ; DEC LR11 1 ; BLE.S LR12 LR15 {{ tag }}_ready ;;
    SET LR12 LR15 ;;
{{ tag }}_ready:
    SUB LR10 LR10 LR12 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
{% if split %}
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    DEC LR9 1 ;;
{{ tag }}_inner:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; DEC LR12 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; BGT.S LR12 CR1 {{ tag }}_next ;;
    B {{ tag }}_end ;;
{{ tag }}_next:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ;;
    DEC LR9 1 ; B {{ tag }}_inner ;;
{% else %}
    BLE.S LR12 CR1 {{ tag }}_last ;;
    DEC LR12 1 ;;
    BLE.S LR12 CR1 {{ tag }}_penultimate ;;
    DEC LR12 1 ;;
{{ tag }}_inner:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; INC LR11 1 ; DEC LR12 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; BGT.S LR12 CR1 {{ tag }}_inner ;;
{{ tag }}_penultimate:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ;;
{{ tag }}_last:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ;;
{% endif %}
{{ tag }}_end:
    BNE LR10 CR0 {{ tag }}_chunk ;;
    B store ;;
{% endmacro %}
    {{ reduce('single', false) }}
    {{ reduce('split', true) }}

store:
    BGT.S LR7 LR15 full ;;
{# An all-zero NX8 row reloads as a tiny nonzero. Keep a scale sentinel
   outside the live 64 lanes so the live zeros survive the pack exactly. #}
{% macro stage(tag) %}
    INC LR14 64 ;;
    DEC LR14 64 ; BNE {{ cr.n }} LR14 {{ tag }}_plain ;;
    INC LR14 2 ; MULT.EE LR15 {{ cr.sentinel }} 0 LR14 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR14 ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.results }} LR13 ;;
    DEC LR14 2 ; B {{ tag }}_saved ;;
{{ tag }}_plain:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.results }} LR13 ;;
{{ tag }}_saved:
{% endmacro %}
{% macro output(half) %}
    {% if half == 'H' %}{{ stage('tail') }}{% else %}ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.results }} LR13 ;;{% endif %}
    INC LR13 1 ;;
{% endmacro %}
    {{ output('H') }}
    ADD LR0 LR0 {{ cr.stride }}.H ; DEC LR5 1 ; BGT.S LR5 CR1 row ;;
finish_head:
    DEC LR4 1 ; ADD LR3 LR3 {{ cr.n }} ;;
    BEQ LR4 CR0 next_group ;;
normalize:
    BLT.S LR3 LR15 head ;;
    DEC LR3 128 ; INC LR2 1 ; B normalize ;;
full:
    {{ output('L') }}
    DEC LR7 128 ; INC LR6 1 ; B tile ;;
next_group:
    ADD LR1 LR1 {{ cr.group_rows }}.L ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    B pack_results ;;

{# The heads view may cover a contiguous prefix of a wider stored tensor.
   Walk its flattened head matrices, rather than interleaving heads. #}
contiguous_group:
    SET LR12 LR15 ;;
    INC LR12 1 ;;
    BEQ {{ cr.group_rows }}.H LR12 pair_group ;;
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 {{ cr.mh }}.H ;;
contiguous_head:
    SET LR5 {{ cr.mh }}.L ;;
contiguous_row:
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR8 LR0 ;;
    SUB LR11 LR15 {{ cr.n }} ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR9 {{ cr.k_config }}.L ;;
contiguous_chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR10 CR0 ; SET LR12 LR15 ;;
    DEC LR10 1 ; INC LR8 1 ;;
contiguous_k:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; DEC LR12 1 ;;
    MULT.RC.VE LR7 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR9 1 ;;
contiguous_normalize:
    ADD LR7 LR7 {{ cr.n }} ; BLT.S LR7 LR11 contiguous_advanced ;;
    DEC LR7 128 ; INC LR6 1 ; BLE.S {{ cr.n }} LR15 contiguous_advanced ;;
contiguous_normalize_more:
    BLT.S LR7 LR15 contiguous_advanced ;;
    DEC LR7 128 ; INC LR6 1 ; B contiguous_normalize_more ;;
contiguous_advanced:
    BEQ LR9 CR0 contiguous_store ;;
    BNE LR12 CR0 contiguous_k ;;
    B contiguous_chunk ;;
contiguous_store:
    {{ stage('contiguous') }}
    INC LR13 1 ; ADD LR0 LR0 {{ cr.stride }}.H ; DEC LR5 1 ; BGT.S LR5 CR1 contiguous_row ;;
    SET LR2 LR6 ; SET LR3 LR7 ; DEC LR4 1 ; BGT.S LR4 CR1 contiguous_head ;;
    B pack_results ;;

{# A contiguous 64-column head packs two consecutive K rows per RHS row.
   Reuse that row for both products, fetching the next row one pair ahead. #}
pair_group:
    SET LR2 CR0 ; SET LR4 {{ cr.mh }}.H ; SET LR3 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 64 ;;
pair_head:
    SET LR5 {{ cr.mh }}.L ;;
pair_row:
    SET LR6 LR2 ; SET LR8 LR0 ; SET LR9 {{ cr.k_config }}.L ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
pair_chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR10 CR0 ; SET LR12 LR15 ;;
    DEC LR10 1 ; INC LR8 1 ; DEC LR12 4 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ;;
pair_loop:
    MULT.RC.VE LR3 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; INC LR6 1 ;;
    MULT.RC.VE LR7 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; BLT.S LR10 LR12 pair_loop ;;
    MULT.RC.VE LR3 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; INC LR6 1 ;;
    MULT.RC.VE LR7 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR9 128 ; BGT.S LR9 LR15 pair_chunk ;;
    {{ stage('pair') }}
    INC LR13 1 ; ADD LR0 LR0 {{ cr.stride }}.H ; DEC LR5 1 ; BGT.S LR5 CR1 pair_row ;;
    SET LR2 LR6 ; DEC LR4 1 ; BGT.S LR4 CR1 pair_head ;;
    B pack_results ;;

{# A single B window covers any head whose width divides 128. For a
   one-element K tail, pipeline the full chunks with no per-chunk bounds
   calculation, and swap A rows in the last multiply of each chunk. #}
{% macro aligned_step(acc, branch='') %}
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; {{ acc }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L {{ branch }} ;;
{% endmacro %}
aligned_head:
    SET LR12 LR15 ; SET LR8 CR0 ; DEC LR13 1 ;;
    DEC LR12 3 ; DEC LR8 1 ;;
aligned_row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR9 LR2 ; SET LR10 {{ cr.k_config }}.H ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; SET LR11 LR8 ;;
    {{ aligned_step('ACC.ADD.FIRST') }}
aligned_inner:
    {{ aligned_step('ACC.ADD', '; BLT.S LR11 LR12 aligned_inner') }}
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ; INC LR11 1 ; DEC LR10 1 ; BGT.S LR10 CR1 aligned_next ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; ADD LR9 LR9 {{ cr.stride }}.L ; SET LR11 CR0 ;;
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR13 1 ; INC LR0 1 ;;
    {{ stage('aligned') }}
    DEC LR5 1 ; BGT.S LR5 CR1 aligned_row ;;
    INC LR13 1 ; B finish_head ;;
aligned_next:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; ADD LR9 LR9 {{ cr.stride }}.L ; SET LR11 LR8 ; B aligned_inner ;;

fast_head:
    DEC LR13 1 ;;
    SET LR12 {{ cr.k_config }}.L ; SET LR8 {{ cr.k_config }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR15 ;;
    DEC LR12 4 ; DEC LR8 1 ; ADD LR7 LR3 LR15 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    ADD LR10 LR2 {{ cr.stride }}.L ;;
fast_row:
    SET LR9 LR10 ; SET LR11 CR0 ; ADD LR0 LR0 {{ cr.stride }}.H ; MULT.RC.VE LR7 LR14 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR14 ;;
fast_inner:
    INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; BLT.S LR11 LR12 fast_inner ;;
    INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; BEQ LR5 CR1 fast_last ;;
    MULT.RC.VE LR3 LR8 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR13 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {{ stage('fast') }}
    DEC LR5 1 ; B fast_row ;;
fast_last:
    MULT.RC.VE LR3 LR8 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR13 1 ;;
    {{ stage('fast_final') }}
    INC LR13 1 ; B finish_head ;;

{# Repack completed vectors. Move eight contiguous values per reshape word
   on the 64-column path; the sentinel lanes are never selected. #}
{% macro half64(slot, offset) %}
    SET LR6 LR3 ; SET LR7 LR4 ; SET LR8 LR3 ;;
    SET LR9 LR4 ;;
{% if offset %}
    ADDBI LRD8 64 ;;
{% endif %}
{% for block in range(8) %}
    MULT.RC.VE {{ slot }} CR1 0 LR1 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if block > 0 %}; ADDBI LRD6 8 ; ADDBI LRD8 8 {% endif %};;
{% endfor %}
{% endmacro %}
pack_results:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; INC LR6 64 ; INC LR7 128 ;;
    INC LR8 2 ; ADD LR9 LR7 LR7 ;;
    BNE {{ cr.n }} LR6 pack_general ;;
    SET LR10 LR7 ; SET LR11 LR9 ; SET LR3 CR0 ;;
    INC LR3 3 ;;
{% for byte in [2,1,0] %}
{% for bit in range(8) %}
    ADD LR3 LR3 LR3 ;;
{% endfor %}
{% if byte %}
    INC LR3 {{ byte }} ;;
{% endif %}
{% endfor %}
    SET LR6 LR3 ; SET LR7 LR3 ;;
    ADDBI LRD6 4 ;;
    SET LR4 LR7 ;;
pack64_head:
    SET LR5 {{ cr.mh }}.L ;;
pack64_pair:
    LD.MULT.CYCLIC LR0 {{ cr.results }} LR10 ;;
    INC LR0 1 ;;
    {{ half64('LR10', false) }}
    BEQ LR5 CR1 pack64_odd ;;
    LD.MULT.CYCLIC LR0 {{ cr.results }} LR11 ;;
    {{ half64('LR11', true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR0 1 ; INC LR2 1 ; DEC LR5 2 ;;
    BNE LR5 CR0 pack64_pair ;;
    B pack64_end ;;
pack64_odd:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
pack64_end:
    BNE LR0 LR13 pack64_head ;;
    HALT ;;

{# One query fits directly in the low half of its packed row. Stream K in
   blocks of 16 to amortize loop control, and use the final MAC of each
   full A row to fetch the next A row. The sum never leaves R_ACC. #}
{% macro stream_b() -%}
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR13 ; ADD LR4 LR4 {{ cr.stride }}.L
{%- endmacro %}
{% macro query_mac(acc='ACC.ADD') -%}
    MULT.RC.VE LR3 LR5 0 LR13 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; {{ acc }} ; INC LR5 1
{%- endmacro %}
direct_setup:
    SET LR2 CR0 ; SET LR3 {{ cr.group_rows }}.H ; SET LR7 CR0 ;;
    DEC LR7 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 111 ; INC LR9 255 ; DEC LR0 1 ;;
direct_group:
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ; SUB LR4 LR1 {{ cr.stride }}.L ; SET LR6 {{ cr.k_config }}.L ;;
    {{ stream_b() }} ; SET LR5 LR7 ;;
    {{ query_mac('ACC.ADD.FIRST') }} ; {{ stream_b() }} ; B direct_block ;;
direct_prefetch:
    {{ stream_b() }} ; SET LR5 LR7 ;;
    {{ query_mac() }} ; {{ stream_b() }} ;;
direct_block:
{% for i in range(16) %}
    {{ query_mac() }} ; {{ stream_b() }} {% if i == 15 %}; BLT.S LR5 LR8 direct_block {% endif %};;
{% endfor %}
{% for i in range(14) %}
    {{ query_mac() }} ; {{ stream_b() }} ;;
{% endfor %}
    {{ query_mac() }} ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ; DEC LR6 128 ; BGT.S LR6 LR9 direct_prefetch ;;
    {{ stream_b() }} ; SET LR5 LR7 ; DEC LR6 3 ; BEQ LR6 CR1 direct_tail_last ;;
direct_tail:
    {{ query_mac() }} ; {{ stream_b() }} ; BLT.S LR5 LR6 direct_tail ;;
direct_tail_last:
    {{ query_mac() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.group_rows }}.L ;;
    INC LR2 1 ; BNE LR1 {{ cr.all_group_rows }} direct_group ;;
    HALT ;;

pack_general:
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
pack_head:
    SET LR5 {{ cr.mh }}.L ;;
pack_pair:
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    MULT.VE LR12 CR0 0 LR12 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
pack_query:
    SET LR9 {{ cr.n }} ;;
pack_source:
    SET LR6 CR0 ; BNE LR11 CR0 pack_lane ;;
    LD.MULT R0 LR0 {{ cr.results }} ;;
    INC LR0 1 ;;
pack_lane:
    BNE LR11 CR0 pack_step ;;
    MULT.EE LR6 CR1 0 LR12 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD14 LRD2 7 ;;
pack_step:
    INC LR6 1 ; INC LR8 1 ; DEC LR9 1 ;;
    ADDBI LRD2 1 ; BNE LR8 LR7 pack_advance ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR8 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; MULT.VE LR12 CR0 0 LR12 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
pack_advance:
    BEQ LR9 CR0 pack_query_end ;;
    BEQ LR6 LR7 pack_source ;;
    B pack_lane ;;
pack_query_end:
    BNE LR10 CR0 pack_pair_end ;;
    SET LR10 CR1 ; BNE LR5 CR1 pack_query ;;
    SET LR11 CR1 ; B pack_query ;;
pack_pair_end:
    BEQ LR8 CR0 pack_count ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
pack_count:
    DEC LR5 2 ; BGT.S LR5 LR10 pack_check ;;
    B pack_head_end ;;
pack_check:
    BGT.S LR5 CR0 pack_pair ;;
pack_head_end:
    BNE LR0 LR13 pack_head ;;
    HALT ;;
