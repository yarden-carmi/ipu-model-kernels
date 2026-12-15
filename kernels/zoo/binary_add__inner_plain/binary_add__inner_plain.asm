    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR5 CR0 ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
{% macro chunk(last) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.in1 }} ; ADD LR4 LR1 CR0 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail ~ '.L') if last else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if not last %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
{% endmacro %}
plane:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range((in0_d2 + 127) // 128) %}
    {{ chunk(i == (in0_d2 + 127) // 128 - 1) }}
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.last_plane }} plane ;;
    HALT ;;
{% else %}
plane:
    SET LR3 CR0 ;;
group:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.in1 }} ; ADD LR4 LR1 CR0 ;;
    {% if in0_d2 % 128 == 0 %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} group ;;
    {% else %}
    BEQ LR3 {{ cr.last_group }} last ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} group ;;
    last:
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
    {% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.last_plane }} plane ;;
    HALT ;;
{% endif %}
