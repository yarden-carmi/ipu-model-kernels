    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
    INC LR4 128 ;;
{% for c in range(in0_d1) %}
{% for rep in range(out0_d1 // in0_d1) %}
    SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 {{ c }} ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy_{{ c }}_{{ rep }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.channels }} ; INC LR5 1 ; BLT.S LR5 {{ cr.copy_end }} copy_{{ c }}_{{ rep }} ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    SET LR3 CR0 ;;
    INC LR3 {{ c * 8 }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    SET LR3 CR0 ;;
    INC LR3 {{ c }} ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR4 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
