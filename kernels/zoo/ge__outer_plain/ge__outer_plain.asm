{% macro border(tag, count) %}
    SET LR9 CR0 ;;
{{ tag }}:
    LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ count }} {{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR8 CR0 ;;
    LD.MULT R1 LR0 {{ cr.ones }} ; INC LR8 128 ;;
batch_loop:
    {{ border('top', 'LR12') }}
    SET LR5 CR0 ;;
height_loop:
    {{ border('left', 'LR14') }}
    SET LR6 CR0 ;;
width_loop:
    SET LR7 CR0 ;;
chunk_loop:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.quarter }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR8 {{ cr.negone }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR2 1 ; INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR7 LR14 chunk_loop ;;
    INC LR6 1 ;;
    BLT.S LR6 LR13 width_loop ;;
    {{ border('right', 'LR14') }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.height }} height_loop ;;
    {{ border('bottom', 'LR12') }}
    INC LR4 1 ;;
    BLT.S LR4 LR15 batch_loop ;;
    HALT ;;
