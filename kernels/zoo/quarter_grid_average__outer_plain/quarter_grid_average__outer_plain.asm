{% macro pixel(first) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR1 {{ cr.weight_fp32 if format == 'fp32' else cr.weight }} 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR5 {{ cr.one }}.L ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR1 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
group:
    SET LR9 CR0 ; SET LR5 CR0 ;;
row:
    SET LR10 CR0 ; SET LR11 LR8 ;;
col:
    BGE.S LR4 {{ cr.out0_d2 }} zero ;;
    SET LR7 LR11 ;;
{% for y in range(4) %}
    SET LR6 LR7 ;;
{% for x in range(4) %}
    {{ pixel(y == 0 and x == 0) }}
{% if x != 3 %}
    INC LR6 1 ;;
{% endif %}
{% endfor %}
{% if y != 3 %}
    ADD LR7 LR7 {{ cr.w }} ;;
{% endif %}
{% endfor %}
    BEQ CR0 CR0 next ;;
zero:
    MULT.EE LR1 CR0 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ;;
next:
    INC LR5 1 ; INC LR10 1 ; INC LR11 2 ;;
    BLT.S LR5 LR13 not_full ;;
    BLT.S LR4 {{ cr.out0_d2 }} normal_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    BEQ CR0 CR0 stored_full ;;
normal_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored_full:
    INC LR2 1 ; SET LR5 CR0 ;;
not_full:
    BLT.S LR10 {{ cr.out0_d3 }} col ;;
    ADD LR8 LR8 LR14 ; INC LR4 1 ; INC LR9 1 ;;
    BLT.S LR9 LR0 row ;;
    BEQ LR5 CR0 group_done ;;
    BLT.S LR4 {{ cr.out0_d2 }} normal_partial ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    BEQ CR0 CR0 stored_partial ;;
normal_partial:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.partial }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored_partial:
    INC LR2 1 ;;
group_done:
    INC LR3 1 ;;
    BLT.S LR3 LR12 group ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.out0_d1 }} channel ;;
    HALT ;;
