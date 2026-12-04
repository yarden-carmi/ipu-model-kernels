{% macro gather(name) %}
    SET LR8 CR0 ; SET LR0 CR0 ; SET LR1 LR14 ;;
gather_{{ name }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD0 1 ; ADDBI LRD2 1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD0 1 ; ADDBI LRD2 31 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD0 1 ; ADDBI LRD2 1 ;;
    MULT.VE LR4 CR1 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD0 -3 ; ADDBI LRD2 -31 ; ADD LR5 LR5 {{ lr.chunks }} ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ lr.width }} gather_{{ name }} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR7 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    MULT.VE LR4 CR0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR7 CR1 ;;
    INC LR7 2 ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
channel:
    SET LR13 CR0 ;;
row:
    MULT.VE LR4 CR0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
{{ gather('a') }}
    ADDBI LRD2 32 ;;
{{ gather('b') }}
    SET LR7 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR7 CR1 ;;
    INC LR7 2 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.threshold_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    SET LR7 CR1 ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.sixth_nx }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.temp }} LR4 ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR7 CR1 ;;
    INC LR7 2 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.epsilon }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR4 {{ cr.epsilon }} 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; INC LR13 2 ;;
    BLT.S LR13 {{ lr.height }} row ;;
    SUB LR5 LR5 {{ cr.stride }} ; ADD LR14 LR14 {{ cr.step }} ; INC LR15 1 ;;
    BEQ LR15 {{ lr.channels_count }} finished ;;
    BGE.S LR14 CR0 channel ;;
    SET LR14 CR0 ; INC LR5 1 ;;
    BEQ CR0 CR0 channel ;;
finished:
    HALT ;;
