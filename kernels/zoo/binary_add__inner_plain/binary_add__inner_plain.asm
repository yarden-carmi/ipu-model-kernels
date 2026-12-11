    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR4 CR0 ; SET LR10 CR0 ;;
    INC LR4 128 ;;
{% for batch in range(in0_d0) %}
{% for group in range((in0_d1 + 127) // 128) %}
    SET LR1 LR10 ;;
{% for chunk in range((in0_d2 + 127) // 128) %}
    SET LR6 CR0 ;;
col_{{ batch }}_{{ group }}_{{ chunk }}:
    SET LR2 LR8 ; SET LR3 {{ cr.minus_one }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
gather_{{ batch }}_{{ group }}_{{ chunk }}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR3 {{ cr.gather_limit }} gather_{{ batch }}_{{ group }}_{{ chunk }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R1 LR1 {{ cr.operand }} ; INC LR3 1 ; SET LR7 LR1 ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 {{ (in0_d1 + 127) // 128 }} ; INC LR6 1 ; BLT.S LR6 {{ cr.limit }} col_{{ batch }}_{{ group }}_{{ chunk }} ;;
    INC LR8 1 ;;
{% endfor %}
    INC LR8 {{ 128 * ((in0_d2 + 127) // 128) - ((in0_d2 + 127) // 128) }} ;;
    INC LR10 1 ;;
{% endfor %}
{% if batch + 1 < in0_d0 %}
{% for j in range((in0_d2 - 1) * ((in0_d1 + 127) // 128)) %}
    INC LR10 1 ;;
{% endfor %}
{% endif %}
{% endfor %}
    HALT ;;
