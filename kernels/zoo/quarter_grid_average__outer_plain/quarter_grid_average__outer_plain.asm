{% macro pixel(first) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR1 {{ cr.weight_fp32 if format == 'fp32' else cr.weight }} 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR5 {{ cr.one }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR10 LR11 ;;
col:
    SET LR1 CR0 ;;
channel:
    SET LR4 CR0 ; SET LR8 LR10 ; SET LR5 CR0 ;;
row:
    SET LR7 LR8 ;;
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
    INC LR5 1 ; INC LR4 1 ; ADD LR8 LR8 LR14 ;;
    BLT.S LR5 LR12 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR5 CR0 ;;
not_full:
    BLT.S LR4 {{ cr.out0_d2 }} row ;;
    BEQ LR5 CR0 row_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
row_done:
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.out0_d1 }} channel ;;
    INC LR3 1 ; INC LR10 2 ;;
    BLT.S LR3 {{ cr.out0_d3 }} col ;;
    INC LR0 1 ; ADD LR11 LR11 LR13 ;;
    BLT.S LR0 {{ cr.out0_d0 }} batch ;;
    HALT ;;
