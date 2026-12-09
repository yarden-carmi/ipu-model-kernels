{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d1 <= 128 and out0_d0 * out0_d2 * out0_d3 > 1 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_row{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_row:
    {{ fast(true) }}
    {{ fast(false) }}
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR5 CR0 ;;
outer:
{% if out0_d1 > 128 %}
    SET LR6 CR1 ;;
chunks:
    {{ row(cr.full ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.width }} chunks ;;
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.limit }} outer ;;
    HALT ;;
{% endif %}
