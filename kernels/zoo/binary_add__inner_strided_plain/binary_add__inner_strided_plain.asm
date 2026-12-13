{% macro copy_channel(label, second=false) %}
    SET LR1 CR0 ; SET LR2 {% if second %}LR3{% else %}CR0{% endif %} ; SET LR4 CR0 ;;
    {% if second %}INC LR1 1 ; INC LR2 1 ;;{% endif %}
    {% if in2_d2 > 1 %}
    # Prime the first half. The second store word prefetches the next pair
    # (or the final cache row on the last trip).
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR1 2 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR2 {{ cr.output_step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR1 2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.copy_limit }} {{ label }} ;;
    {% endif %}
{% endmacro %}
{% macro finish_channel(second=false) %}
    SET LR6 CR0 ;;
    {% if second %}INC LR6 1 ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR5 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR2 {{ cr.output_step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ;;
    INC LR5 2 ;;
    {{ copy_channel('channel0') }}
    {{ finish_channel() }}
    {{ copy_channel('channel1', true) }}
    {{ finish_channel(true) }}
    HALT ;;
