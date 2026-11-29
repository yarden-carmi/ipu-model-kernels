    INC LR2 128 ;;
loop:
{% for i in range((out0_d0 * 256 + 127) // 128) %}
{% if i * 128 < out0_d0 * out0_d1 %}
{% set mask = cr.tail ~ '.L' if (i + 1) * 128 > out0_d0 * out0_d1 else 'CR15.L' %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% else %}
    SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endif %}
{% endfor %}
    BLT.S LR1 {{ cr.rows }} loop ;;
    HALT ;;
