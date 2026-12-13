{% macro copy(prefetch, label='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ADD LR3 LR2 {{ cr.output_step }} {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in2 }}{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR4 1 {% if prefetch %}; INC LR1 2{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 {% if prefetch %}; BLT.S LR4 {{ cr.copy_limit }} {{ label }}{% endif %} ;;
{% endmacro %}
{% macro channel(label, second=false) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    {% if second %}INC LR1 1 ; ADD LR2 LR2 {{ cr.output_step }} ;; ADD LR2 LR2 {{ cr.output_step }} ;;{% endif %}
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
    INC LR1 2 ;;
{{ label }}:
    {{ copy(true, label) }}
    {{ copy(false) }}
    SET LR6 CR0 ;;
    {% if second %}INC LR6 1 ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR3 LR2 {{ cr.output_step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR0 CR0 ;;
    {{ channel('channel0') }}
    {{ channel('channel1', true) }}
    HALT ;;
