{% macro row(mask, loop=false) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR5 1 {% if loop %}; INC LR7 1 ; BLT.S LR7 {{ cr.fullrows }} row_loop{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ;;
channel:
    SET LR7 CR0 ;;
row_loop:
    {{ row('CR14', true) }}
{% if out0_d2 % 2 %}
    {{ row('CR15') }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.channels }} channel ;;
    HALT ;;
