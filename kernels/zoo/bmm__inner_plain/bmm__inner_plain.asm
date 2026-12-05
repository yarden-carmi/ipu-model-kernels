{# Accumulate an output row across N. Cyclic loads align the head's
   columns and merge a second physical row when the head straddles two. #}
{% macro product(first=false) %}
    MULT.RC.VE LR3 LR12 0 LR6 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load_next() %}
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR6 ; ADD LR11 LR11 {{ cr.rhs_row_stride }}
{%- endmacro %}
{% macro split_product(first=false) %}
    {{ load_next() }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.rhs_next }} LR9 ;;
    {{ product(first) }} ; INC LR12 1 ; BLT.S LR12 LR8 reduce_split ;;
{% endmacro %}
    INC LR9 128 ; SET LR7 {{ cr.k }} ; SET LR8 {{ cr.k }} ;;
    DEC LR7 3 ; DEC LR8 2 ;;
group:
    SET LR2 LR10 ; SET LR3 CR0 ; SET LR4 {{ cr.in0_d1 }} ;;
normalize:
    BLT.S LR3 LR9 head ;;
    DEC LR3 128 ; INC LR2 1 ;;
    B normalize ;;
head:
    ADD LR14 LR3 {{ cr.n }} ; SET LR5 {{ cr.m }} ;;
row:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SUB LR11 LR2 {{ cr.rhs_row_stride }} ; SET LR12 CR0 ;;
    DEC LR12 1 ; BGT.S LR14 LR9 split_first ;;
    # The first load primes the pipeline; the final multiply does not load.
    {{ load_next() }} ; BEQ {{ cr.k }} CR1 single_first ;;
    {{ product(true) }} ; {{ load_next() }} ; INC LR12 1 ; BEQ LR8 CR0 single_last ;;
reduce_single:
    {{ product() }} ; {{ load_next() }} ; INC LR12 1 ; BLT.S LR12 LR7 reduce_single ;;
single_last:
    {{ product() }} ; INC LR12 1 ; B store ;;
single_first:
    {{ product(true) }} ; INC LR12 1 ; B store ;;
split_first:
    {{ split_product(true) }}
    B store ;;
reduce_split:
    {{ split_product() }}
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; DEC LR5 1 ;;
    BNE LR5 CR0 row ;;
    DEC LR4 1 ; ADD LR3 LR3 {{ cr.n }} ;;
    BNE LR4 CR0 normalize ;;
    ADD LR10 LR10 {{ cr.rhs_group_stride }} ; DEC LR15 1 ;;
    BNE LR15 CR0 group ;;
    HALT ;;
