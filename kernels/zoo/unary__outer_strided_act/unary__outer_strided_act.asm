{% set chunkn = (in0_d1 + 127) // 128 %}
{% macro seg_body() %}
{% for h in range(2) %}
{% for j in range(32) %}
{% set g = h * 32 + j %}
    MULT.RC.VE LR0 CR1 0 LR15 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if g > 0 %}; ADDBI LRD6 2{% endif %}{% if g < 63 %}; INC LR2 {{ chunkn }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ; SET LR15 CR0 ;;
chunk_loop:
    SET LR13 {{ cr.lane_full }} ; BNE LR3 {{ cr.chunk_last }} lane_limit_done ;;
    SET LR13 {{ cr.lane_tail }} ;;
lane_limit_done:
    SET LR8 CR0 ;;
lane_loop:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR8 ;;
    SET LR11 LR10 ; SET LR9 CR0 ;;
block_loop:
    SET LR2 LR11 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {{ seg_body() }}
    SET LR2 LR11 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    ADD LR2 LR2 {{ cr.step_batch }} ; ADDBI LRD6 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {{ seg_body() }}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR11 LR11 {{ cr.step_block }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.block_count }} block_loop ;;
    INC LR8 1 ;;
    BLT.S LR8 LR13 lane_loop ;;
    INC LR10 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunk_count }} chunk_loop ;;
    HALT ;;
