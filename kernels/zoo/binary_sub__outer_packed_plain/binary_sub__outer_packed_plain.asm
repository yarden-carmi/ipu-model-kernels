{% macro subtract_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.rows_end }} row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ;;
    INC LR3 128 ; DEC LR8 1 ; DEC LR1 1 ;;
channel:
    LD.MULT R1 LR2 {{ cr.c0 }} ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
{% if in0_d1 > 64 %}
row:
    {{ subtract_row(true) }}
{% endif %}
    {# The final row does not prefetch across the channel boundary. #}
    {{ subtract_row(false) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.inner }} channel ;;
    HALT ;;
