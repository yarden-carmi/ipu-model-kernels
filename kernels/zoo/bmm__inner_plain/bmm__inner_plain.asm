{# Each A row supplies 128 successive K scalars. Stream B vectors into
   the cyclic register, loading a second row only for a straddling tile. #}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    INC LR15 128 ; SET LR13 CR0 ; SET LR14 CR0 ;;
group:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR4 {{ cr.mh }}.H ;;
head:
    SET LR5 {{ cr.mh }}.L ;;
    SET LR12 CR0 ;;
    INC LR12 64 ;;
    BEQ {{ cr.n_config }}.L LR12 dot_head ;;
    BNE {{ cr.k_config }}.H CR0 aligned_head ;;
    ADD LR7 LR3 {{ cr.n_config }}.L ;;
    BGT.S LR7 LR15 row ;;
    BGT.S {{ cr.k_config }}.L LR15 row ;;
    SET LR12 CR1 ;;
    INC LR12 2 ;;
    BGT.S {{ cr.k_config }}.L LR12 fast_head ;;
row:
    SET LR6 LR2 ; SET LR7 {{ cr.n_config }}.L ;;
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
{% macro split_next(branch='') %}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR15 ; INC LR9 1 ;;
    DEC LR9 1 {{ branch }} ;;
{% endmacro %}
    {{ split_next() }}
{{ tag }}_inner:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR11 1 ; DEC LR12 1 ; ADD LR9 LR9 {{ cr.stride }}.L ; BGT.S LR12 CR1 {{ tag }}_next ;;
    B {{ tag }}_end ;;
{{ tag }}_next:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    {{ split_next('; B ' ~ tag ~ '_inner') }}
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
    DEC LR4 1 ; ADD LR3 LR3 {{ cr.n_config }}.L ;;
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

{# A head whose width divides 128 never straddles a B row. Pipeline B
   through all full K chunks and use a bounded final chunk (1..128). #}
{% macro aligned_step(acc, branch='') %}
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; {{ acc }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }}.L {{ branch }} ;;
{% endmacro %}
aligned_head:
    SET LR12 LR15 ; SET LR8 CR0 ; DEC LR13 1 ;;
    DEC LR12 3 ; DEC LR8 1 ; SET LR7 {{ cr.k_config }}.L ;;
    SET LR10 {{ cr.k_config }}.H ;;
aligned_tail_count:
    DEC LR7 128 ; DEC LR10 1 ; BGT.S LR10 CR1 aligned_tail_count ;;
    DEC LR7 2 ;;
aligned_row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR9 LR2 ; SET LR10 {{ cr.k_config }}.H ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; SET LR11 LR8 ; INC LR0 1 ;;
    {{ aligned_step('ACC.ADD.FIRST') }}
aligned_inner:
    {{ aligned_step('ACC.ADD', '; BLT.S LR11 LR12 aligned_inner') }}
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR11 1 ; DEC LR10 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; ADD LR9 LR9 {{ cr.stride }}.L ; SET LR11 LR8 ; INC LR0 1 ; BNE LR10 CR0 aligned_inner ;;
    BLT.S LR7 CR0 aligned_store ;;
aligned_tail:
    {{ aligned_step('ACC.ADD', '; BLT.S LR11 LR7 aligned_tail') }}
aligned_store:
    MULT.RC.VE LR3 LR11 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR11 1 ; INC LR13 1 ; DEC LR5 1 ; BGT.S LR5 CR1 aligned_row ;;
    INC LR13 1 ; B finish_head ;;

{# Reindex the RHS of one head by (K chunk, column, K lane).
   Dot products then use the complete K vector in each MULT word. #}
dot_head:
    SET LR5 {{ cr.k_config }}.L ; SET LR6 LR2 ; SET LR7 CR0 ;;
    DEC LR7 1 ; DEC LR0 1 ; DEC LR13 1 ;;
transpose_chunk:
    SET LR8 LR3 ; SET LR12 LR5 ; BLE.S LR5 LR15 transpose_width ;;
    SET LR12 LR15 ;;
transpose_width:
    SUB LR5 LR5 LR12 ;;
transpose_column:
    SET LR9 LR6 ; SET LR10 LR12 ; SET LR11 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR10 1 ; DEC LR11 1 ; BEQ LR12 CR1 transpose_last ;;
transpose_lane:
    MULT.EE LR8 CR1 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR11 {{ cr.n_config }}.H ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.stride }}.L ; INC LR11 1 ; DEC LR10 1 ; BGT.S LR10 CR1 transpose_lane ;;
transpose_last:
    MULT.EE LR8 CR1 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR11 {{ cr.n_config }}.H ; INC LR11 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.rhs_tile }} LR7 ; INC LR7 1 ; INC LR8 1 ; ADD LR10 LR3 {{ cr.n_config }}.L ;;
    BLT.S LR8 LR10 transpose_column ;;
    ADD LR6 LR9 {{ cr.stride }}.L ; BNE LR5 CR0 transpose_chunk ;;

    SET LR5 {{ cr.mh }}.L ; SET LR12 CR0 ;;
    INC LR12 61 ;;
dot_row:
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ; SET LR10 {{ cr.stride }}.H ;;
    DEC LR7 1 ;;
dot_chunk:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; SET LR11 CR0 ; INC LR0 1 ;;
    LD.MULT R0 LR7 {{ cr.rhs_tile }} ; INC LR7 1 ; DEC LR11 1 ;;
{% macro dot_product() -%}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.ds }}.L ; INC LR11 1 ;
{%- endmacro %}
dot_col:
    {{ dot_product() }} LD.MULT R0 LR7 {{ cr.rhs_tile }} ; INC LR7 1 ; BLT.S LR11 LR12 dot_col ;;
    {{ dot_product() }} DEC LR10 1 ; BGT.S LR10 CR1 dot_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR5 1 ; BGT.S LR5 CR1 dot_row ;;
    INC LR0 1 ; INC LR13 1 ; B finish_head ;;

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
