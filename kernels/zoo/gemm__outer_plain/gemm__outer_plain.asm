{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro step(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load() }}{% endmacro %}
{% macro body(prefix, short) %}
{{ prefix }}_row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
{{ prefix }}_tile:
    SET LR2 LR8 ; {{ step('CR1', first=true) }} ; SET LR9 {{ cr.k }} ;;
{% if short %}
{% for i in range(3) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ step('LR3') }} ; ADD LR2 LR2 {{ cr.pitch }}{% if loop.last %} ; DEC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
{{ prefix }}_loop_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR9 1 ;;
    {{ step('LR3') }} ; ADD LR2 LR2 {{ cr.pitch }} ; BNE LR9 CR0 {{ prefix }}_loop_k ;;
{% endif %}
{% if not short %}    DEC LR6 1 ;;
{% endif %}
    BEQ LR6 CR0 {{ prefix }}_last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B {{ prefix }}_tile ;;
{{ prefix }}_last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; DEC LR10 1 ;;
{% if short %}
    INC LR5 1 ; INC LR11 1 ; INC LR3 1 ;;
    INC LR12 1 ; BEQ LR11 {{ cr.in0_d1 }} {{ prefix }}_next_batch ;;
{% else %}
    INC LR5 1 ;;
    INC LR11 1 ; INC LR3 1 ; INC LR12 1 ;;
    BEQ LR11 {{ cr.in0_d1 }} {{ prefix }}_next_batch ;;
{% endif %}
    BNE LR12 LR14 {{ prefix }}_row ;;
    SET LR12 CR0 ; DEC LR3 128 ; INC LR8 1 ; B {{ prefix }}_row ;;
{{ prefix }}_next_batch:
    ADD LR13 LR13 {{ cr.batchstride }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR8 LR13 ; SET LR3 CR0 ;;
    BNE LR10 CR0 {{ prefix }}_row ;;
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    BEQ {{ cr.k }} {{ cr.three }} short_gate ;;
{{ body('normal', false) }}
short_gate:
    BNE {{ cr.tiles }} CR1 normal_row ;;
short_init:
    SET LR1 LR14 ; SET LR6 LR14 ; SET LR7 LR14 ;;
    INC LR6 128 ; INC LR7 128 ;;
    INC LR7 128 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR6 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR7 ; INC LR4 1 ;;
short_row:
    LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR2 LR8 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR2 {{ cr.pitch }} ;;
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR6 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR7 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; DEC LR10 1 ;;
    INC LR5 1 ; INC LR11 1 ; INC LR3 1 ;;
    INC LR12 1 ; BEQ LR11 {{ cr.in0_d1 }} short_batch ;;
    BNE LR12 LR14 short_row ;;
    SET LR12 CR0 ; DEC LR3 128 ; INC LR8 1 ; B short_row ;;
short_batch:
    ADD LR13 LR13 {{ cr.batchstride }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR8 LR13 ; SET LR3 CR0 ;;
    BNE LR10 CR0 short_row ;;
    HALT ;;
