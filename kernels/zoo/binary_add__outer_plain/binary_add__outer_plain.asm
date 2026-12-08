{% macro group() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.m0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.limit }} loop ;;
{% endmacro %}
{% if out0_d1 <= 128 or out0_d1 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
{% if out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
    {{ group() }}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.m0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.width }} ;;
loop_chunks:
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR2 1 ; BEQ LR2 CR1 tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; B loop_chunks ;;
tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.m0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR2 {{ cr.width }} ; BLT.S LR1 {{ cr.limit }} more ;;
    HALT ;;
more:
    INC LR1 1 ; B loop_chunks ;;
{% endif %}
