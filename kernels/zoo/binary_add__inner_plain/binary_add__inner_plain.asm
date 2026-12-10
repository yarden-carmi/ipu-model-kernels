{% macro add_row(mask, prefetch, label='loop', limit=cr.penultimate) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ limit }} {{ label }}{% endif %} ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 or out0_d2 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row(cr.tail ~ '.L', true) }}
{% endif %}
    {{ add_row(cr.tail ~ '.L', false) }}
    HALT ;;
{% else %}
outer:
    SET LR2 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_row(cr.full ~ '.L', false) }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.chunks_last }} chunk ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_row(cr.tail ~ '.L', false) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.rows_last }} outer ;;
    HALT ;;
{% endif %}
