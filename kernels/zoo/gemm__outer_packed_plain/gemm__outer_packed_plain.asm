{% set f = cr.live ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro loadx() %}ADD LR5 LR5 {{ cr.plane }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0{% endmacro %}
{% macro chunk(count, label, limit, control='') %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.w }} ; SET LR7 LR15 ;;
{% if count > 1 %}
{{ label }}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR7 1 ; {{ loadx() }} ; BLT.S LR7 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR7 1 {{ control }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
    INC LR11 128 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
batch:
    SET LR3 CR0 ; SET LR4 {{ cr.s0_n }} ;;
channel:
    SET LR8 LR1 ; SET LR9 {{ cr.plane }} ;;
row:
    SET LR6 LR3 ; SUB LR5 LR8 {{ cr.plane }} ; INC LR2 1 ; LD.MULT R1 LR2 {{ cr.in1 }} ;;
    MULT.VE LR11 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.w }} ;;
    MULT.VE LR11 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; SET LR10 {{ cr.groups }} ; {{ loadx() }} ;;
{% if s0_k >= 128 %}
k_group:
    {{ chunk(128, 'full_k', 'LR14') }}
{% if s0_k > 128 %}
{% if not s0_k % 128 %}
    BEQ LR10 CR1 k_done ;;
{% endif %}
    {{ loadx() }} ; DEC LR10 1 ; BNE LR10 CR1 k_group ;;
{% endif %}
{% endif %}
{% if s0_k % 128 %}
    {{ chunk(s0_k % 128, 'tail_k', 'LR12') }}
{% endif %}
k_done:
{% if out0_d3 % (128 // out0_d2) %}
    BEQ LR9 CR1 tail ;;
{% endif %}
    {{ store(cr.live) }}
    INC LR8 1 ; DEC LR9 1 ; BNE LR9 CR1 row ;;
{% if out0_d3 % (128 // out0_d2) %}
    B next_channel ;;
tail:
    {{ store(cr.tail) }}
next_channel:
{% endif %}
    ADD LR3 LR3 {{ cr.weights_per_channel }} ; DEC LR4 1 ; BNE LR4 CR1 channel ;;
    BLT.S LR1 {{ cr.batch_end }} advance_batch ;;
    HALT ;;
advance_batch:
    ADD LR1 LR1 LR13 ; B batch ;;
