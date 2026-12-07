{% macro row(last=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; {% if last %}HALT{% else %}LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.loop_bound }} loop{% endif %} ;;
{% endmacro %}
    {# LR0 and LR5 are zero at reset, including for the first load. #}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.store_start }} ;;
{% if rows > 1 %}
loop:
    {{ row() }}
{% endif %}
    {{ row(true) }}
