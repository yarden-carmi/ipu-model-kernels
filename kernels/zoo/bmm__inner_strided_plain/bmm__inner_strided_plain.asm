{# The recorded query view walks storage in batch/head/query order.
   The RHS view walks K contiguously within each key. #}
{% macro write(ds) %}
    BEQ LR3 CR0 direct_{{ ds }} ;;
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.rotated }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.rotated }} LR14 ;;
    MULT.RC.VE LR14 {{ cr.down }} 0 LR14 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
direct_{{ ds }}:
    INC LR0 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
{% endmacro %}
{% macro dot_product() -%}
    MULT.RC.VV LR5 R0 0 LR14 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ds_full }}.H ; INC LR9 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    DEC LR0 1 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    INC LR15 128 ; SET LR1 CR1 ;;
group:
    SET LR3 CR0 ; SET LR12 {{ cr.head_info }}.H ;;
    SET LR2 {{ cr.in0_d2 }} ;;
head:
    SET LR11 {{ cr.sizes }}.L ;;
query:
    BEQ LR3 CR0 aligned ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR3 {{ cr.up }} 0 LR14 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.rotated }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.rotated }} ; B start_row ;;
aligned:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
start_row:
    SET LR8 LR4 ; SET LR10 {{ cr.sizes }}.H ;;
tile:
    SET LR9 CR0 ; SET LR7 LR10 ; SET LR5 CR0 ; BLE.S LR10 LR15 load_key ;;
    SET LR7 LR15 ;;
load_key:
    DEC LR9 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ; INC LR5 64 ;;
    BNE LR5 {{ cr.head_info }}.L generic ;;
    DEC LR7 2 ;;
    BLE.S LR7 CR0 pair_tail ;;
pair:
    {{ dot_product() }} ; SET LR5 CR0 ; DEC LR7 2 ;;
    {{ dot_product() }} ; INC LR5 64 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ; BLT.S CR0 LR7 pair ;;
pair_tail:
    INC LR7 2 ;;
generic:
    SET LR5 CR0 ;;
dot:
    {{ dot_product() }} ; DEC LR7 1 ; BEQ LR7 CR1 store ;;
    ADD LR5 LR5 {{ cr.head_info }}.L ;;
    BLT.S LR5 LR15 dot ;;
    SET LR5 CR0 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR14 ; B dot ;;
store:
    BLE.S LR10 LR15 tail ;;
    {{ write(cr.ds_full) }}
    INC LR8 1 ; DEC LR10 128 ; B tile ;;
tail:
    {{ write(cr.ds_tail) }}
    ADD LR3 LR3 {{ cr.head_info }}.L ; SUB LR2 LR2 {{ cr.head_info }}.L ;;
    BEQ LR2 CR0 query_wrap ;;
    BLT.S LR3 LR15 next_query ;;
    DEC LR3 128 ; INC LR6 1 ; B next_query ;;
query_wrap:
    SET LR3 CR0 ; INC LR6 1 ; SET LR2 {{ cr.in0_d2 }} ;;
next_query:
    DEC LR11 1 ; BNE LR11 CR1 query ;;
    ADD LR4 LR4 {{ cr.sizes }}.H ; DEC LR12 1 ; BNE LR12 CR1 head ;;
    DEC LR13 1 ; BNE LR13 CR1 group ;;
    HALT ;;
