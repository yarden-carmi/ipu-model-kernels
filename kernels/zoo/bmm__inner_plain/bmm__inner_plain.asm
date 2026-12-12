{# Each A row supplies 128 successive K scalars. Stream B vectors into
   the cyclic register, loading a second row only for a straddling tile. #}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    INC LR15 128 ; SET LR13 CR0 ; SET LR14 CR0 ;;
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
    ADD LR1 LR1 {{ cr.group_rows }} ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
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

{# Four A rows share a group.  LR0:LR3 is the current A row/lane;
   LR4 counts the rows used in that group. #}
packed_start:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
packed_group:
    SET LR12 {{ cr.mh }}.H ;;
packed_head:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.mh }}.L ;;
packed_row:
    SET LR6 {{ cr.n }} ; SET LR7 LR1 ;;
packed_tile:
    SET LR8 LR0 ; SET LR9 LR7 ; SET LR10 {{ cr.k_config }}.L ;;
    SET LR11 LR3 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
packed_k:
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; DEC LR10 1 ; BEQ LR10 CR1 packed_store ;;
    ADD LR9 LR9 {{ cr.stride }}.L ; SET LR15 LR11 ;;
    INC LR15 1 ;;
    BLT.S LR15 LR13 packed_load_b ;;
    SET LR11 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR11 1 ;;
packed_load_b:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; B packed_k ;;
packed_store:
    BGT.S LR6 LR13 packed_store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B packed_next_row ;;
packed_store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; DEC LR6 128 ; INC LR7 1 ; B packed_tile ;;
packed_next_row:
    ADD LR3 LR3 {{ cr.k_config }}.L ; INC LR4 1 ; DEC LR5 1 ;;
packed_normalize:
    BLT.S LR3 LR13 packed_normalized ;;
    DEC LR3 128 ; INC LR0 1 ; B packed_normalize ;;
packed_normalized:
    SET LR15 CR0 ; INC LR15 4 ;;
    BNE LR4 LR15 packed_more_rows ;;
    BEQ LR3 CR0 packed_group_aligned ;;
    INC LR0 1 ; SET LR3 CR0 ;;
packed_group_aligned:
    SET LR4 CR0 ;;
packed_more_rows:
    BNE LR5 CR0 packed_row ;;
    BEQ LR4 CR0 packed_head_done ;;
packed_pad:
    ADD LR3 LR3 {{ cr.k_config }}.L ; INC LR4 1 ;;
packed_pad_norm:
    BLT.S LR3 LR13 packed_pad_done ;;
    DEC LR3 128 ; INC LR0 1 ; B packed_pad_norm ;;
packed_pad_done:
    BNE LR4 LR15 packed_pad ;;
    BEQ LR3 CR0 packed_head_done ;;
    INC LR0 1 ;;
packed_head_done:
    DEC LR12 1 ; BGT.S LR12 CR1 packed_head ;;
    ADD LR1 LR1 {{ cr.group_rows }} ;;
    BNE LR1 {{ cr.all_group_rows }} packed_group ;;
    HALT ;;
