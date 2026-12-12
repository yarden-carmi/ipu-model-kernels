{% set group_rows = (4 * in0_d3 + 127) // 128 %}
{% set width_chunks = (in0_d3 + 127) // 128 %}
{% macro row(slot, tag) %}
{% if in0_d3 == 32 or in0_d3 == 64 %}
{% if slot == 0 or (in0_d3 == 64 and slot == 2) %}
    SET LR7 LR5 ;;
    INC LR7 {{ (slot * in0_d3) // 128 }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% endif %}
    MULT.RC.VE LR{{ 8 + slot }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR13 LR1 ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR1 1 ;;
{% else %}
{% for j in range(width_chunks) %}
    SET LR7 LR5 ; SET LR8 CR0 ;;
    INC LR7 {{ (slot * in0_d3) // 128 + j }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; INC LR8 {{ (slot * in0_d3) % 128 }} ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if j == width_chunks - 1 %}{{ cr.tail }}{% else %}CR15{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
{% if in0_d3 == 32 or in0_d3 == 64 %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; INC LR9 {{ in0_d3 }} ;;
{% if in0_d3 == 32 %}
    INC LR10 64 ; INC LR11 96 ;;
{% else %}
    INC LR11 64 ;;
{% endif %}
{% endif %}
channel:
    SET LR4 LR2 ; SET LR6 CR0 ;;
batch:
    SET LR5 LR4 ; SET LR14 CR0 ;;
{% if in0_d2 // 4 %}
group:
{% for slot in range(4) %}{{ row(slot, 'full') }}{% endfor %}
    INC LR5 {{ group_rows }} ; INC LR14 1 ; BLT.S LR14 {{ cr.groups_last }} group ;;
{% endif %}
{% for slot in range(in0_d2 % 4) %}{{ row(slot, 'tail') }}{% endfor %}
    ADD LR4 LR4 {{ cr.batch_step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batch_last }} batch ;;
    ADD LR2 LR2 {{ cr.channel_step }} ; INC LR3 1 ; BLT.S LR3 {{ cr.channels_last }} channel ;;
    HALT ;;
