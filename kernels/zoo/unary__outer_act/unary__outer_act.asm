    SET LR0 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR1 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.denmask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.denmask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SET LR1 CR0 ;;
batch:
    SET LR4 LR6 ; SET LR5 CR0 ;;
channel:
    SET LR2 LR4 ; SET LR3 CR0 ;;
column:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% macro fastrow(last) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.{{ 'H' if last else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ;;
{% if not last %}    INC LR2 1 ;; {% endif %}
{% endmacro %}
{% for i in range((out0_d2 + 127) // 128) %}
    {{ fastrow(loop.last) }}
{% endfor %}
    INC LR3 1 ;;
{% else %}
    SET LR7 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; INC LR1 1 ;;
    BEQ LR7 LR10 last ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 1 ;;
{% endif %}
    ADD LR2 LR2 {{ cr.coladvance }} ; BLT.S LR3 LR13 column ;;
    ADD LR4 LR4 LR10 ; INC LR5 1 ;;
    BLT.S LR5 LR12 channel ;;
    ADD LR6 LR6 {{ cr.colstep }} ; INC LR8 1 ;;
    BLT.S LR8 LR11 batch ;;
    HALT ;;
