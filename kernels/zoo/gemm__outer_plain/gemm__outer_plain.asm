{% macro feature(prefetch=false) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; ADD LR2 LR2 {{ cr.pitch }} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro finish(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR5 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR5 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 LR14 ; SET LR10 LR15 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
batch_row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR6 {{ cr.s0_k }} ;;
{% if s0_k > 1 %}
    DEC LR6 1 ;;
feature_loop:
    {{ feature(true) }}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR6 1 ; BNE LR6 CR1 feature_loop ;;
{% endif %}
    {{ feature() }}
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    {{ finish(cr.full) }}
    B tile ;;
last_tile:
    {{ finish(cr.tail) }}
    DEC LR10 1 ; BEQ LR10 CR1 batch_done ; INC LR11 1 ;;
    BLT.S LR11 LR12 batch_row ;;
    SET LR11 CR0 ; INC LR8 1 ; B batch_row ;;
batch_done:
    DEC LR9 1 ; BEQ LR9 CR1 done ;;
    ADD LR8 LR8 {{ cr.batchstep }} ; SET LR11 CR0 ; SET LR10 LR15 ; B batch_row ;;
done:
    HALT ;;
