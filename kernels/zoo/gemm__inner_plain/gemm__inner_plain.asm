{% set full = cr.sizes ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value.bit_length()-1,-1,-1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // 2**i) % 2 %}    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro chunk(next) %}
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1{% if next %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head_loop:
    SET LR6 CR0 ; SET LR7 LR3 ;;
row_loop:
    SET LR8 LR7 ; SET LR9 LR2 ; SET LR10 CR0 ;;
channel_loop:
    SET LR9 LR2 ;;
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.sizes }}.H ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ cr.sizes }}.H ; INC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
    {{ chunk(not loop.last) }}
{% endfor %}
{% else %}
    SET LR11 CR0 ;;
chunk_loop:
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR10 {{ full }} ; INC LR8 1 ; INC LR9 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.counts }}.L chunk_more ;;
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{ cr.width }} channel_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    ADD LR2 LR2 {{ cr.batch_rows }} ; INC LR6 1 ; BLT.S LR6 {{ cr.height_last }} row_loop ;;
    SET LR2 CR0 ; SET LR3 LR8 ; INC LR5 1 ; BLT.S LR5 {{ cr.tap_step }} head_loop ;;
    HALT ;;
{% if (k + 127) // 128 > 32 %}
chunk_more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; B chunk_loop ;;
{% endif %}
