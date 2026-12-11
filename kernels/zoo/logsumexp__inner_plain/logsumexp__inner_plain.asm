{% macro correction() %}
    LD.MULT R0 LR0 {{ cr.ones }} ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(6) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.floor }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endmacro %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.ones }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
{% for i in range(4) %}
    MULT.VE LR0 {{ cr.eighth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.floor }} LR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
batch:
    SET LR4 CR0 ;;
block:
    SET LR5 CR0 ; ADD LR1 LR6 LR4 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
{% if reduction > 1 %}
reduce:
    ADD LR1 LR1 {{ cr.blocks }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    BLT.S LR5 {{ cr.reduction }} reduce ;;
{% endif %}
    INC LR4 1 ;;
    BEQ LR4 {{ cr.blocks }} last ;;
    {{ correction() }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BEQ CR0 CR0 block ;;
last:
    {{ correction() }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ; ADD LR6 LR6 {{ cr.batch_rows }} ;;
    BLT.S LR3 {{ cr.in0_d0 }} batch ;;
    HALT ;;
