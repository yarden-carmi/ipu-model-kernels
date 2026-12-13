{% macro add_row(prefetch, mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.limit }} loop{% endif %} ;;
{% endmacro %}
{% macro simple(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
{% if out0_d3 > 128 and out0_d3 % 128 != 0 %}
    SET LR1 CR0 ; SET LR3 CR0 ;;
row:
    SET LR2 CR0 ;;
full_chunk:
    {{ simple('CR15.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.width_limit }} full_chunk ;;
    {{ simple(cr.tail ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.row_limit }} row ;;
    HALT ;;
{% else %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 * ((out0_d3 + 127) // 128) > 1 %}
loop:
    {{ add_row(true, cr.tail ~ '.L') }}
{% endif %}
    {{ add_row(false, cr.tail ~ '.L') }}
    HALT ;;
{% endif %}
