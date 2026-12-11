    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
channel:
    SET LR7 CR0 ;;
height:
    SET LR1 LR8 ; SET LR3 CR0 ; SET LR6 CR0 ;;
width:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR4 LR7 ;;
{% for i in range(2) %}
{% if i and in0_d2 == 128 %}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR7 ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;;
    INC LR3 1 {% if in0_d2 < 128 %}; INC LR4 {{ in0_d2 }}{% endif %} ;;
{% endfor %}
    INC LR1 1 ; INC LR6 2 ;;
    BLT.S LR6 {{ cr.width }} width ;;
    LD.MULT R1 LR5 {{ cr.operand }} ; SET LR4 CR0 ;;
    INC LR4 128 ;;
    MULT.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.height }} height ;;
    ADD LR8 LR8 {{ cr.plane }} ;;
    BLT.S LR5 {{ cr.rows }} channel ;;
    HALT ;;
