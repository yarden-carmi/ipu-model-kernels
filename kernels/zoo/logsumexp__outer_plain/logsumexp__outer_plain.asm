{% macro correction() %}
    LD.MULT R0 LR0 {{ cr.ones }} ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(3) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% endmacro %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.ones }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
column:
    SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    BEQ LR5 {{ cr.last }} single ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR2 {{ cr.full }}.L ; INC LR5 1 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    BEQ LR5 {{ cr.last }} final_chunk ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR2 {{ cr.full }}.L ; INC LR5 1 ; B chunk ;;
final_chunk:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR2 {{ cr.tail }}.L ; B next ;;
single:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR2 {{ cr.tail }}.L ;;
next:
    INC LR2 1 ; INC LR3 1 ;;
    BEQ LR2 {{ cr.lanes }} store_full ;;
    BLT.S LR3 {{ cr.columns }} column ;;
    B store_tail ;;
store_full:
    {{ correction() }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR2 CR0 ;;
    BLT.S LR3 {{ cr.columns }} column ;;
    HALT ;;
store_tail:
    {{ correction() }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; HALT ;;
