{% set chunks = (out0_d1 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR13 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
{% for i in range(chunks) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if i == chunks - 1 else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% if i == chunks - 1 %} ; BLT.S LR2 {{ cr.loop_limit }} loop{% endif %} ;;
{% endfor %}
    HALT ;;
