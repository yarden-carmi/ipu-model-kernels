{% macro run_chunk(ds, label) %}
    ADD LR1 LR8 LR6 ; ADD LR7 LR4 LR6 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; SUB LR3 LR1 {{ cr.chunks }} ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR5 {{ cr.pixels }} last_{{ label }} ;;
pixel_{{ label }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR1 LR1 {{ cr.chunks }} ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR5 {{ cr.pixels_loop }} pixel_{{ label }} ;;
last_{{ label }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR3 LR3 {{ cr.chunks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ;;
batch_loop:
    SET LR6 CR0 ; BEQ {{ cr.chunks_last }} CR0 final_chunk ;;
chunk_loop:
    {{ run_chunk(cr.active, 'full') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.chunks_last }} chunk_loop ;;
final_chunk:
    {{ run_chunk(cr.tail, 'tail') }}
    ADD LR8 LR8 {{ cr.pixel_rows }} ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR2 1 ; BLT.S LR2 {{ cr.batch }} batch_loop ;;
    HALT ;;
