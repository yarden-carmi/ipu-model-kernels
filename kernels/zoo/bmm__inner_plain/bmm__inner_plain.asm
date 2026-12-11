{# Each A row supplies 128 successive K scalars. Stream B vectors into
   the cyclic register, loading a second row only for a straddling tile. #}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    INC LR15 128 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    BNE {{ cr.group_rows }}.H CR0 contiguous_group ;;
group:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 {{ cr.mh }}.H ;;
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
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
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
    LD.MULT.CYCLIC LR9 {{ cr.b_next }} LR15 ;;
{{ tag }}_inner:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; DEC LR12 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; BGT.S LR12 CR1 {{ tag }}_next ;;
    B {{ tag }}_end ;;
{{ tag }}_next:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    LD.MULT.CYCLIC LR9 {{ cr.b_next }} LR15 ; B {{ tag }}_inner ;;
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
{% macro output(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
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
    HALT ;;

{# The heads view may cover a contiguous prefix of a wider stored tensor.
   Walk its flattened head matrices, rather than interleaving heads. #}
contiguous_group:
    SET LR7 CR0 ;;
    INC LR7 64 ;;
    BNE {{ cr.n }} LR7 contiguous_generic ;;
    BNE {{ cr.k_config }}.L LR15 contiguous_generic ;;
    B contiguous_pair_group ;;
contiguous_generic:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 {{ cr.mh }}.H ;;
contiguous_head:
    SET LR5 {{ cr.mh }}.L ;;
contiguous_row:
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR8 LR0 ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR9 {{ cr.k_config }}.L ;;
contiguous_chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR10 CR0 ; SET LR12 LR15 ;;
    DEC LR10 1 ; INC LR8 1 ;;
contiguous_k:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR7 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR9 1 ; DEC LR12 1 ;;
    ADD LR7 LR7 {{ cr.n }} ;;
contiguous_normalize:
    BLT.S LR7 LR15 contiguous_advanced ;;
    DEC LR7 128 ; INC LR6 1 ; BLE.S {{ cr.n }} LR15 contiguous_advanced ;;
    B contiguous_normalize ;;
contiguous_advanced:
    BEQ LR9 CR0 contiguous_store ;;
    BNE LR12 CR0 contiguous_k ;;
    B contiguous_chunk ;;
contiguous_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; ADD LR0 LR0 {{ cr.stride }}.H ; DEC LR5 1 ; BGT.S LR5 CR1 contiguous_row ;;
    SET LR2 LR6 ; SET LR3 LR7 ; DEC LR4 1 ; BGT.S LR4 CR1 contiguous_head ;;
    HALT ;;

{# A flattened 64-column head packs two successive K rows per B row.
   Consume both halves before loading the next row. #}
contiguous_pair_group:
    SET LR2 LR1 ; SET LR4 {{ cr.mh }}.H ; DEC LR13 1 ;;
contiguous_pair_head:
    SET LR5 {{ cr.mh }}.L ;;
contiguous_pair_row:
    SET LR6 LR2 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR6 1 ;;
    DEC LR11 1 ; INC LR12 62 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR6 1 ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ;;
    MULT.RC.VE LR7 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR6 1 ;;
contiguous_pair_loop:
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ;;
    MULT.RC.VE LR7 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR6 1 ; DEC LR12 1 ; BGT.S LR12 CR1 contiguous_pair_loop ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ;;
    MULT.RC.VE LR7 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR11 1 ; ADD LR0 LR0 {{ cr.stride }}.H ;;
    DEC LR5 1 ; BGT.S LR5 CR1 contiguous_pair_row ;;
    INC LR2 64 ; DEC LR4 1 ; BGT.S LR4 CR1 contiguous_pair_head ;;
    HALT ;;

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
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR0 1 ; DEC LR5 1 ; BGT.S LR5 CR1 aligned_row ;;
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
    MULT.RC.VE LR3 LR8 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR5 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ; B fast_row ;;
fast_last:
    MULT.RC.VE LR3 LR8 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
    INC LR13 1 ; B finish_head ;;
