{% macro channel(c) %}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 {{ c }} ; DEC LR2 1 ;;
{% if c %}    ADD LR2 LR2 {{ cr.dup }} ;; ADD LR2 LR2 {{ cr.dup }} ;; {% endif %}
    ADD LR3 LR2 {{ cr.dup }} ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy_{{ c }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR4 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 2 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BLT.S LR1 {{ cr.lastcopy }} copy_{{ c }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; SET LR5 CR0 ; INC LR2 1 ; INC LR3 1 ;;
    INC LR5 {{ c }} ; SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR5 {{ cr.in1 }} ; INC LR7 63 ; SET LR9 CR0 ;;
    INC LR9 127 ;;
sum_{{ c }}:
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR9 1 ; INC LR7 1 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; INC LR6 1 ; BLT.S LR7 LR8 sum_{{ c }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR8 CR0 ;;
    INC LR4 2 ; INC LR8 127 ;;
    {{ channel(0) }}
    {{ channel(1) }}
    HALT ;;
