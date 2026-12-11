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
    SET LR1 CR0 ;;
outer:
    SET LR2 LR1 ; SET LR3 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR3 1 ; ADD LR2 LR2 {{ cr.blocks }} ;;
inner:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR3 1 ; ADD LR2 LR2 {{ cr.blocks }} ;;
    BLT.S LR3 {{ cr.reduction }} inner ;;
    {{ correction() }}
    INC LR1 1 ;;
    BEQ LR1 {{ cr.blocks }} last ;;
    DEC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B outer ;;
last:
    DEC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
