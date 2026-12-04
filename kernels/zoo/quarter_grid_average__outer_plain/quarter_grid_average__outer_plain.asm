{% macro pixel(first, advance) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR9 {{ cr.weight_fp32 if format == 'fp32' else cr.weight }} 0 LR9 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} {% if advance %}; INC LR6 1 {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR3 LR1 ; SET LR4 CR0 ;;
out_y:
    SET LR5 LR3 ; SET LR7 CR0 ;;
out_x:
    SET LR8 LR5 ;;
{% for y in range(4) %}
    SET LR6 LR8 ;;
{% for x in range(4) %}
    {{ pixel(y == 0 and x == 0, x != 3) }}
{% endfor %}
{% if y != 3 %}
    ADD LR8 LR8 {{ cr.w }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR2 ;;
    INC LR2 1 ; INC LR5 2 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.out0_d3 }} out_x ;;
    ADD LR3 LR3 {{ cr.vertical_step }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d2 }} out_y ;;
    ADD LR1 LR1 LR15 ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} batch ;;
    SET LR15 LR13 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR13 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR3 CR0 ;;
batch2:
    SET LR3 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
column:
    SET LR5 LR3 ; SET LR10 CR0 ;;
item:
    ADD LR12 LR2 LR5 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR11 {{ cr.valid }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ;;
    ADD LR5 LR5 {{ cr.out0_d3 }} ; INC LR10 1 ; ADDBI LRD8 1 ;;
    BLT.S LR10 {{ cr.out0_d2 }} item ;;
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 LR15 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ;;
    BLT.S LR3 {{ cr.out0_d3 }} row ;;
    ADD LR2 LR2 LR14 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.out0_d0 }} batch2 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d1 }} channel ;;
    HALT ;;
