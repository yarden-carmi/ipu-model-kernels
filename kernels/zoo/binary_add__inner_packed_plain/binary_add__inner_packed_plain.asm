{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
pair:
{% for i in range((2 * out0_d3 + 255) // 256 * 2) %}
{% if i < (2 * out0_d3 + 127) // 128 - 1 %}
    {{ row(cr.full ~ '.L') }}
{% elif i == (2 * out0_d3 + 127) // 128 - 1 %}
    {{ row(cr.valid_tail ~ '.L') }}
{% else %}
    {{ row(cr.zero ~ '.L') }}
{% endif %}
{% endfor %}
    INC LR2 1 ; BLT.S LR2 {{ cr.pair_limit }} pair ;;
    HALT ;;
