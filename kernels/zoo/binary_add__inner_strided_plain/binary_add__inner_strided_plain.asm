    SET LR3 {{ cr.minus_one }} ; SET LR4 {{ cr.half }} ;;
{% for h in range(out0_d1) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR0 CR0 ;;
{% if h // (out0_d1 // in2_d1) %}    INC LR1 {{ h // (out0_d1 // in2_d1) }} ;;{% endif %}
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy_{{ h }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.lane_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR1 {{ in2_d1 }} ; INC LR2 1 ; INC LR3 1 ; BLT.S LR2 {{ cr.copy_limit }} copy_{{ h }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lane_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    SET LR1 CR0 ;;
{% if h // (out0_d1 // in0_d1) %}    INC LR1 {{ h // (out0_d1 // in0_d1) }} ;;{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lane_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE {% if (h // (out0_d1 // in1_d1)) % 2 %}LR4{% else %}LR0{% endif %} CR1 0 LR0 {{ cr.lane_tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if h == out0_d1 - 1 %}; HALT{% endif %} ;;
{% endfor %}
