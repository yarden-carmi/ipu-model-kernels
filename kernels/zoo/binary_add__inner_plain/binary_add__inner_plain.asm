{% macro chunk(mask) %}
    LD.MULT R0 LR1 {{ cr.in2 }} ; ADD LR5 LR4 {{ cr.width }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}
{% if out0_d3 <= 128 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR5 LR4 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {% if prefetch %}; INC LR1 1 ; INC LR4 2 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR1 {{ cr.limit }} fast_loop{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR3 CR0 ;;
row:
{% if out0_d3 > 128 %}
    SET LR2 CR0 ;;
full_chunk:
    {{ chunk('CR15.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.width_limit }} full_chunk ;;
{% endif %}
    {{ chunk(cr.tail ~ '.L') }}
    ADD LR4 LR4 {{ cr.width }} ; INC LR3 1 ; BLT.S LR3 {{ cr.row_limit }} row ;;
    HALT ;;
{% endif %}
