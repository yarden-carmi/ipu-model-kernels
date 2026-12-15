{% macro add(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d2 == 64 and out0_d1 % 2 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 // 2 > 1 %}
fast:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast ;;
{% endif %}
    {{ add(cr.full) }}
    HALT ;;
{% else %}
outer:
{% for g in range((out0_d1 + ([1, 128 // out0_d2] | max) - 1) // ([1, 128 // out0_d2] | max)) if (out0_d1 + ([1, 128 // out0_d2] | max) - 1) // ([1, 128 // out0_d2] | max) <= 32 %}
{% for c in range((out0_d2 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add(cr.last if g == (out0_d1 + ([1, 128 // out0_d2] | max) - 1) // ([1, 128 // out0_d2] | max) - 1 else cr.full) }}
{% endfor %}
{% endfor %}
{% if (out0_d1 + ([1, 128 // out0_d2] | max) - 1) // ([1, 128 // out0_d2] | max) > 32 %}
    SET LR2 CR0 ;;
inner:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add(cr.full) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} inner ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add(cr.last) }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.limit }} outer ;;
    HALT ;;
{% endif %}
