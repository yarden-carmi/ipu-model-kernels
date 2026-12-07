    DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.all }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.input_ds }}.L {{ cr.qf_const0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 LR0 ;;
{% for outer in range(out0_d0) %}
{% for channel in range(out0_d2) %}
{% for chunk in range((out0_d1 + 127) // 128) %}
    LD.MULT.CYCLIC LR1 {{ cr.const0 }} LR0 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.all }}.L {{ cr.qf_const0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail if chunk == ((out0_d1 + 127) // 128 - 1) else cr.all }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR3 LR1 ; INC LR1 1 ;;
{% endfor %}
    INC LR2 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
