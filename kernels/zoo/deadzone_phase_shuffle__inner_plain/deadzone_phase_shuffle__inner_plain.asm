{% macro filter(offset) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR10 CR1 ;;
    INC LR10 2 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.threshold_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    SET LR10 CR1 ;;
    INC LR10 1 ;;
    ACTIVATE.QUANTIZE relu6 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.sixth_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR4 ;;
    MULT.RC.VV LR4 R0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR10 CR1 ;;
    INC LR10 2 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR3 {{ cr.dst1 }} ;;
    ADDBI LRD2 113 ;;
    MULT.VE LR4 {{ cr.sentinel }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    SET LR10 CR0 ;;
{% if offset %}
    INC LR10 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.all_lanes }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
    ADD LR5 LR5 {{ lr.height }} ;;
{% endmacro %}
{% macro row(name) %}
{{ filter(0) }}
{{ filter(1) }}
    MULT.VE LR4 CR0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR0 {{ lr.src0 }} ; SET LR1 {{ lr.src1 }} ;;
    SET LR2 {{ cr.dst0 }} ; SET LR3 {{ cr.dst1 }} ;;
    SET LR10 CR0 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
g0_{{ name }}:
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD0 8 ; ADDBI LRD2 16 ; INC LR10 1 ;;
    BLT.S LR10 {{ lr.groups }} g0_{{ name }} ;;
    SET LR10 CR1 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    SET LR0 {{ lr.src0 }} ; SET LR1 {{ lr.src1 }} ;;
    SET LR2 {{ cr.dst0 }} ; SET LR3 {{ cr.dst1 }} ;;
    ADDBI LRD2 1 ; SET LR10 CR0 ;;
g1_{{ name }}:
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD0 8 ; ADDBI LRD2 16 ; INC LR10 1 ;;
    BLT.S LR10 {{ lr.groups }} g1_{{ name }} ;;
    SET LR10 CR1 ;;
    INC LR10 2 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    MULT.VE LR4 CR0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR10 ;;
    MULT.VE LR4 CR0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR10 CR1 ;;
    INC LR10 2 ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
site:
{{ row('a') }}
{{ row('b') }}
    SUB LR5 LR5 {{ lr.height }} ;;
    SUB LR5 LR5 {{ lr.height }} ;;
    SUB LR5 LR5 {{ lr.height }} ;;
    SUB LR5 LR5 {{ lr.height }} ; INC LR7 1 ;;
    INC LR5 1 ;;
    BLT.S LR7 {{ lr.height }} site ;;
    SET LR7 CR0 ; INC LR8 1 ;;
    ADD LR5 LR5 {{ lr.height }} ;;
    ADD LR5 LR5 {{ lr.height }} ;;
    ADD LR5 LR5 {{ lr.height }} ;;
    BLT.S LR8 {{ lr.channels_count }} site ;;
    HALT ;;
