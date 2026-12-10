    SET LR0 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ;;
    SET LR3 CR0 ;;
    SET LR4 CR0 ;;
{% macro plane(input, qf) %}
    SET LR1 CR0 ;;
plane_{{ input }}:
    LD.MULT R0 LR1 {{ cr[input] }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr[qf] }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR4 {{ cr.four }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    {% if in0_d0 % 128 %}
    INC LR1 1 ;;
    BEQ LR1 {{ cr.rows }} last_{{ input }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B plane_{{ input }} ;;
last_{{ input }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    {% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} plane_{{ input }} ;;
    {% endif %}
{% endmacro %}
    INC LR4 128 ;;
    {{ plane('in0', 'qf_in0') }}
    {{ plane('in1', 'qf_in1') }}
    HALT ;;
