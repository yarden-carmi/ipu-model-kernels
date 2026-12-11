{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro dot_step() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.step }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR5 1 ; SET LR15 {{ cr.batches }} ;;
batch:
    SET LR14 {{ cr.batch_rows }} ; SET LR11 LR7 ; SET LR8 LR6 ;;
    SET LR3 LR6 ; SET LR12 CR0 ;;
    DEC LR12 64 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR10 {{ cr.k }} ; SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k <= 32 %}
{% for i in range(k) %}
    {{ dot_step() }}
{% endfor %}
{% else %}
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR2 LR2 {{ cr.step }} ; DEC LR10 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR10 CR1 dot ;;
{% endif %}
    DEC LR9 1 ; DEC LR4 1 ; BEQ LR9 CR1 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR11 LR11 {{ cr.batch_step }} ; INC LR12 1 ; DEC LR14 1 ; BEQ LR14 CR1 next_batch ;;
    {% if in0_d0 * 64 >= 128 %}
    BLT.S LR11 {{ cr.lanes }} no_lane_wrap ;;
    DEC LR11 128 ; INC LR8 1 ;;
no_lane_wrap:
    {% endif %}
    {% if in0_d1 > 64 %}
    BLT.S LR12 CR0 row ;;
    SET LR12 CR0 ; SET LR11 LR7 ;;
    DEC LR12 64 ;;
    ADD LR3 LR3 LR13 ;;
    SET LR8 LR3 ;;
    {% endif %}
    B row ;;
next_batch:
    INC LR7 1 ; DEC LR15 1 ; BEQ LR15 CR1 finished ;;
    BLT.S LR7 {{ cr.lanes }} batch ;;
    SET LR7 CR0 ; INC LR6 1 ; B batch ;;
finished:
    HALT ;;
