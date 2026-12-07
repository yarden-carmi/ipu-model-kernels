{% macro pair(first) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 1 ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ;;
    SET LR8 LR3 ;;
{% for k in range(2) %}
{% for j in range(4) %}
    MULT.EE LR8 {{ cr.weight_fp32 if format == 'fp32' else cr.weight }} 0 LR9 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first and k == 0 and j == 0 else '' }} LR5 {{ cr.one }}.L ;;
{% if j != 3 %}
    INC LR8 1 ;;
{% endif %}
{% endfor %}
{% if k == 0 %}
    SET LR8 LR3 ;;
    ADD LR8 LR8 LR15 ;;
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR10 CR0 ;;
row:
    SET LR4 CR0 ; SET LR11 CR0 ;;
col:
    SET LR5 CR0 ; ADD LR6 LR1 LR4 ;;
channel:
    {{ pair(true) }}
    INC LR6 1 ;;
    {{ pair(false) }}
    DEC LR6 3 ; INC LR5 1 ;;
    ADD LR6 LR6 {{ cr.channel_step }} ;;
    BLT.S LR5 {{ cr.out0_d1 }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR4 2 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.out0_d3 }} col ;;
    INC LR3 2 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d2 }} row ;;
    ADD LR1 LR1 {{ cr.batch_step }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} batch ;;
    HALT ;;
