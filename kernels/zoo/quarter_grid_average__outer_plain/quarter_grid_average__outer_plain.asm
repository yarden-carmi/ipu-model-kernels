{% macro pixel() %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR10 {{ cr.weight }} 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; INC LR6 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR10 CR0 ;;
channel:
    SET LR3 LR1 ; SET LR4 CR0 ;;
group:
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR11 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    MULT.EE LR9 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR9 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
row:
    SET LR5 LR3 ; SET LR7 CR0 ;;
col:
    SET LR8 LR5 ;;
{% for y in range(4) %}
    SET LR6 LR8 ;;
{% for x in range(4) %}
    {{ pixel() }}
{% endfor %}
{% if y != 3 %}
    ADD LR8 LR8 {{ cr.w }} ;;
{% endif %}
{% endfor %}
    INC LR11 1 ; INC LR5 2 ; INC LR7 1 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR11 LR6 next_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR14 1 ; SET LR11 CR0 ;;
    MULT.EE LR9 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR9 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
next_col:
    BLT.S LR7 {{ cr.out0_d3 }} col ;;
    ADD LR3 LR3 {{ cr.vertical_step }} ; INC LR4 1 ; INC LR12 1 ;;
    BEQ LR4 {{ cr.out0_d2 }} finish_group ;;
    SET LR6 CR0 ;;
    INC LR6 9 ;;
    BLT.S LR12 LR6 row ;;
finish_group:
    BEQ LR11 CR0 pad_group ;;
    BEQ LR4 {{ cr.out0_d2 }} last_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    BEQ CR0 CR0 tail_stored ;;
last_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
tail_stored:
    INC LR2 1 ; INC LR14 1 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    MULT.EE LR9 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR9 CR1 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
pad_group:
    BEQ LR14 {{ cr.group_rows }} next_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.group_rows }} pad_group ;;
next_group:
    BLT.S LR4 {{ cr.out0_d2 }} group ;;
    INC LR10 1 ;;
    BLT.S LR10 LR13 channel ;;
    ADD LR1 LR1 LR15 ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} batch ;;
    HALT ;;
