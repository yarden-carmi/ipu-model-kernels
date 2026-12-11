{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR7 1 ; INC LR5 1 ; BNE LR5 LR12 tile ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR15 {{ cr.batches }} ;;
    DEC LR15 1 ;;
batch:
    SET LR6 LR8 ; SET LR11 LR13 ;;
    DEC LR6 1 ; DEC LR11 1 ;;
position:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR1 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ; {{ weight() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; SET LR3 CR0 ;;
    SET LR10 {{ cr.slot }} ; DEC LR3 1 ; {{ weight() }} ;;
{% if s0_k % 128 %}
    BNE LR9 CR0 lane ;;
    SET LR10 {{ cr.last_lane }} ;;
{% if s0_k % 128 == 1 %}
    B last_lane ;;
{% endif %}
{% endif %}
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 LR10 lane ;;
last_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR5 LR12 tail ;;
{% endif %}
    {{ store(cr.full) }}
{% if s0_n % 128 %}
    B next_position ;;
tail:
    {{ store(cr.tail) }}
next_position:
{% endif %}
    ADD LR1 LR1 {{ cr.chunks }} ; SUB LR6 LR6 {{ cr.blocks }} ;;
    DEC LR11 1 ; ADD LR6 LR6 LR14 ; BNE LR11 CR0 position ;;
    ADD LR8 LR8 {{ cr.blocks }} ; DEC LR15 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
