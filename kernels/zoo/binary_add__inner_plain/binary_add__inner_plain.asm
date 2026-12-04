    SET LR5 CR1 ; SET LR6 CR1 ; SET LR1 {{ cr.minus_one }} ;;
    INC LR5 127 ; INC LR6 255 ;;
{% if (out0_d2 + 127) // 128 <= 32 %}
    LD.MULT R1 LR3 {{ cr.in1 }} ;;
{% endif %}
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128) %}
    MULT.EE LR5 CR1 0 LR7 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if i == (out0_d2 + 127) // 128 - 1 else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR0 1 {% if i == (out0_d2 + 127) // 128 - 1 %}; INC LR4 1 ; INC LR5 1 ; BEQ LR4 {{ cr.rows_minus_one }} finish{% endif %} ;;
{% endfor %}
{% else %}
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR2 CR0 ;;
inner:
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.EE LR5 CR1 0 LR7 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR2 {{ cr.width }} last ;;
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; B advance ;;
last:
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR0 1 ;;
{% endif %}
{% if (out0_d2 + 127) // 128 > 32 %}
    BEQ LR4 {{ cr.rows }} finish ;;
{% endif %}
    BLT.S LR5 LR6 outer ;;
    SET LR5 CR1 ; INC LR3 1 ;;
    INC LR5 127 {% if (out0_d2 + 127) // 128 <= 32 %}; LD.MULT R1 LR3 {{ cr.in1 }}{% endif %} ; B outer ;;
{% if (out0_d2 + 127) // 128 > 32 %}
advance:
    INC LR0 1 ; B inner ;;
{% endif %}
finish:
    HALT ;;
