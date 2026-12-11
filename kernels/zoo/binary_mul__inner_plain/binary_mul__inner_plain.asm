{# Gather a column within one channel plane, then write its height chunk. #}
{% macro gather() %}
    MULT.RC.VE LR0 {% if in0_d3 == 128 %}{{ cr.eighth }}{% else %}CR1{% endif %} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR15 CR0 ; DEC LR1 1 ;;
batch:
    SET LR8 CR0 ; SET LR9 LR3 ;;
width:
    SET LR10 CR0 ; SET LR11 LR9 ;;
channel:
    SET LR12 CR0 ; SET LR13 LR11 ;;
height_chunk:
    SET LR7 CR0 ; INC LR12 1 ; SET LR14 CR0 ;;
    INC LR14 128 ; BNE LR12 {{ cr.height_chunks }} load ;;
    SET LR14 {{ cr.height_tail }} ;;
load:
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ; DEC LR14 1 ;;
    BEQ LR14 CR0 last_row ;;
    {{ gather() }} ; ADD LR13 LR13 {{ cr.chunks }} ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ; DEC LR14 1 ; BEQ LR14 CR1 advance_last ;;
gather_rows:
    {{ gather() }} ; ADDBI LRD6 1 ; ADD LR13 LR13 {{ cr.chunks }} ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ; DEC LR14 1 ; BNE LR14 CR1 gather_rows ;;
advance_last:
    ADDBI LRD6 1 ;;
last_row:
    {{ gather() }} ; ADD LR13 LR13 {{ cr.chunks }} ; BEQ LR12 {{ cr.height_chunks }} tail_store ;;
    {{ store(cr.ds_pair ~ '.H') }} ; B height_chunk ;;
tail_store:
    {{ store(cr.ds_pair ~ '.L') }} ; ADD LR11 LR11 {{ cr.plane_stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.in0_d1 }} channel ;;
    INC LR8 1 ; INC.MODP2 LR15 CR1 7 ; ADDBI LRD4 1 ;;
    BEQ LR8 {{ cr.in0_d3 }} next_batch ;;
    BNE LR15 CR0 width ;;
    INC LR9 1 ; SET LR5 CR0 ; B width ;;
next_batch:
    ADD LR3 LR3 {{ cr.batch_stride }} ; SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.in0_d0 }} batch ;;
    HALT ;;
