# Each source plane is repeated in three distinct output planes; prefetch the next row while copying.
{% macro store3() %}
    SET LR10 LR7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 {{ cr.step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 {{ cr.step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% endmacro %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
channel:
    SET LR4 CR0 ; LD.MULT R0 LR6 {{ cr.in3 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; SET LR10 LR7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in3 }} ;;
    ADD LR10 LR10 {{ cr.step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 {{ cr.step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR7 1 ; INC LR4 1 ; BLT.S LR4 {{ lr.height }} copy ;;
    LD.MULT R0 LR5 {{ cr.in2 }} ;;
    LD.MULT R1 LR5 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR2 CR0 ;;
stack:
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ;;
    INC LR2 1 ; ADD LR3 LR1 LR8 ; MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
    ADD LR3 LR1 LR8 ; MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.one }}.L ; LD.MULT R1 LR5 {{ cr.in0 }} ;;
    INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{ lr.last }} stack ;;
    {{ store3() }}
    ADD LR7 LR7 {{ cr.step }} ;;
    ADD LR7 LR7 {{ cr.step }} ;;
    INC LR7 1 ;;
    INC LR5 1 ; BLT.S LR5 {{ lr.channels }} channel ;;
    HALT ;;
