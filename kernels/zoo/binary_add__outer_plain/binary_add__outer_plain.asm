    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% if const %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;;
{% if not loop.last %}    INC LR1 1 ;;{% endif %}
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; SET LR5 CR0 ;;
    INC LR5 128 ;;
{% endif %}
    SET LR1 CR0 ;;
outer:
{% for i in range((out0_d2 + 127) // 128) %}
{% if const %}
    MULT.VE LR5 {{ cr.three }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 {% if const %}LR0 {{ cr.one }}{% else %}LR1 {{ cr.in1 }}{% endif %} ; SET LR4 LR1 ;;
    MULT.VE LR0 {% if const %}{{ cr.three }}{% else %}CR1{% endif %} 0 LR0 CR15.L {% if const %}{{ cr.qf_in0 }}{% else %}{{ cr.qf_in1 }}{% endif %}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endif %}
{% endfor %}
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
