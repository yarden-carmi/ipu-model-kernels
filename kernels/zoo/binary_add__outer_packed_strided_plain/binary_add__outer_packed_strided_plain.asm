{% macro chunk(i, n) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 {{ n - 1 }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR14 1 ;;
{% if n > 1 %}
gather_{{ i }}:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR5 {{ stride }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    ADDBI LRD2 1 ; INC LR14 1 ; BLT.S LR14 LR15 gather_{{ i }} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR5 {{ stride }} ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if n < 128 %}{{ cr.tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
{% endmacro %}
    SET LR11 CR0 ; SET LR8 CR0 ; SET LR7 CR0 ;;
    INC LR13 {{ in0_d3 // (128 // in0_d2) }} ;;
batch:
    SET LR10 CR0 ;;
group:
    SET LR6 CR0 ; SET LR12 CR0 ;;
row:
    SET LR5 LR6 ; SET LR4 LR7 ;;
{% for i in range((out0_d2 + 127) // 128) %}
    {{ chunk(i, [128, out0_d2 - 128 * i] | min) }}
{% endfor %}
    INC LR6 1 ; INC LR12 1 ;;
    BLT.S LR12 LR13 row ;;
    INC LR10 1 ; INC LR7 1 ;;
    BLT.S LR10 {{ cr.row_count }} group ;;
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.batch_count }} batch ;;
    HALT ;;
