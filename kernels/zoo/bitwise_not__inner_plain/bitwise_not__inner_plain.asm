# Saturate both signs separately so logical-not handles every nonzero input.
{% macro boost(row) %}
    LD.MULT.CYCLIC LR0 {{ row }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% for i in range(5) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    {% endfor %}
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ row }} LR0 ;;
{% endmacro %}
{% macro run(ds) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.pos }} LR0 ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.neg }} LR0 ;;
    {{ boost(cr.pos) }}
    {{ boost(cr.neg) }}
    LD.MULT.CYCLIC LR0 {{ cr.pos }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    LD.MULT R0 LR0 {{ cr.ones }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.ones }} LR0 ;;
group:
    SET LR3 CR0 ;;
    BEQ LR3 {{ cr.last }} tail ;;
row:
    {{ run(cr.full) }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.last }} row ;;
tail:
    {{ run(cr.tail) }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.groups }} group ;;
    HALT ;;
