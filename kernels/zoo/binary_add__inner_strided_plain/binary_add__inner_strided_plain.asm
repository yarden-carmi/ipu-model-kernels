{% macro copy_channel(selection, label, second=false) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    {% if second %}INC LR1 1 ; ADD LR2 LR2 {{ cr.output_step }} ;; ADD LR2 LR2 {{ cr.output_step }} ;;{% endif %}
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR1 2 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR5 ; INC LR1 2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR2 {{ cr.output_step }} ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.copy_limit }} {{ label }} ;;
{% endmacro %}
{% macro finish_channel(selection, second=false) %}
    SET LR6 CR0 ;;
    {% if second %}INC LR6 1 ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR5 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR2 {{ cr.output_step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ;;
    INC LR5 2 ;;
    {{ copy_channel('on', 'channel0') }}
    {{ finish_channel('on') }}
    {{ copy_channel('on_inv', 'channel1', true) }}
    {{ finish_channel('on_inv', true) }}
    HALT ;;
