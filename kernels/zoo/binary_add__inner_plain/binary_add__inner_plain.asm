{% macro finish(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

{% macro scatter() %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7
{% endmacro %}

{% if in0_d2 % 128 == 0 and 1 <= in0_d2 // 128 <= 32 %}
{% macro full_chunk(i) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; INC LR11 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
gather_fast_{{ i }}:
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR11 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BLT.S LR11 LR13 gather_fast_{{ i }} ;;
    ADDBI LRD2 1 ;;
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ finish('CR15') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    SET LR13 LR14 ;;
    DEC LR13 1 ;;
row_fast:
    ADD LR12 LR8 LR9 ;;
{% for i in range(in0_d2 // 128) %}
    {{ full_chunk(i) }}
{% endfor %}
    BEQ LR5 {{ cr.rows }} done_fast ;;
    INC LR6 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.in0_d1 }} batch_fast ;;
    BLT.S LR6 LR14 row_fast ;;
    SET LR6 CR0 ; INC LR9 1 ; B row_fast ;;
batch_fast:
    ADD LR8 LR8 {{ cr.batch_stride }} ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; B row_fast ;;
done_fast:
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR7 CR0 ;;
    INC LR14 128 ;;
row:
    // LR8 is the batch base, LR9 the d1 block, LR6 the lane.
    ADD LR12 LR8 LR9 ; SET LR10 {{ cr.in0_d2 }} ;;
chunk:
    // Split off the final gather so the pipeline never reads past a chunk.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR1 ;;
    SET LR13 LR14 ; BLT.S LR14 LR10 bound ;;
    SET LR13 LR10 ;;
bound:
    SUB LR10 LR10 LR13 ; DEC LR13 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    BEQ LR13 CR0 last ;;
    // Lane zero needs no destination increment. Prime lane one here.
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; INC LR11 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BEQ LR13 CR1 last_inc ;;
gather:
    // ACC sees the incremented destination; the branch sees the old count.
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR11 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BLT.S LR11 LR13 gather ;;
last_inc:
    ADDBI LRD2 1 ;;
last:
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ LR10 CR0 tail ;;
    {{ finish('CR15') }}
    B chunk ;;
tail:
    {{ finish(cr.tail) }}
    BEQ LR5 {{ cr.rows }} done ;;
    INC LR6 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.in0_d1 }} batch ;;
    BLT.S LR6 LR14 row ;;
    SET LR6 CR0 ; INC LR9 1 ;;
    B row ;;
batch:
    ADD LR8 LR8 {{ cr.batch_stride }} ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    B row ;;
done:
    HALT ;;
{% endif %}
