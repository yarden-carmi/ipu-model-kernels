{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
group:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (2 * out0_d1 + 127) // 128 > 1 %}
row:
    {{ add_row('CR15.L', true) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.full_rows }} row ;;
{% endif %}
    {{ add_row(cr.tail ~ '.L', false) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
