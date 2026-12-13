    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR5 2 ; SET LR8 CR0 ;;
channel:
    SET LR1 LR7 ; SET LR2 LR8 ; SET LR4 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; ADD LR1 LR1 {{ cr.channels }} ; LD.MULT R0 LR1 {{ cr.in2 }} ; ADD LR3 LR2 {{ cr.output_step }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR5 ; ADD LR1 LR1 {{ cr.channels }} ; LD.MULT R0 LR1 {{ cr.in2 }} ; ADD LR9 LR3 {{ cr.output_step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.copy_limit }} copy ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR5 ; SET LR3 LR2 ;;
    {% for i in range(out0_d1 // in2_d1) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.output_step }} ;;
    {% endfor %}
    {% for i in range(out0_d1 // in2_d1) %}
    ADD LR8 LR8 {{ cr.output_step }} ;;
    {% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.channel_limit }} channel ;;
    HALT ;;
