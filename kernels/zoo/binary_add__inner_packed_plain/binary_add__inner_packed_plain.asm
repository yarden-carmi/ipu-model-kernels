{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR2 128 ;;
    SET LR3 CR0 ;;
loop:
    INC LR3 1 ;;
    BEQ LR3 LR14 last ;;
{% for i in range((4 * out0_d3 + 127) // 128) %}
    {{ row(('CR' ~ (8 + i)) ~ '.L') }}
{% endfor %}
    B next ;;
last:
{% for i in range((4 * out0_d3 + 127) // 128) %}
    {{ row(('CR' ~ (12 + i)) ~ '.L') }}
{% endfor %}
    SET LR3 CR0 ;;
next:
    BLT.S LR1 LR13 loop ;;
    HALT ;;
