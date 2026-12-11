{# Reserve the final padding lane as a sentinel so zero scratch rows decode as exact zeros. #}
{% macro sentinel(scale) %}
    MULT.VE LR8 {{ scale }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR8 {{ scale }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
{% endmacro %}
{% macro load_lut(base) %}
    SET LR3 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
{% endmacro %}
{% macro spatial_row(ds) %}
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR7 ; SET LR0 LR9 ; ADD LR5 LR9 {{ lr.batch_rows }} ;;
    MULT.RC.VE LR7 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR7 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in1 }}.L {{ cr.inv }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.inv }} ;;
    MULT.VE LR8 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR7 {{ cr.huge }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ;;
    {{ sentinel('CR1') }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.inv }} ;;
    MULT.RC.VE LR7 {{ cr.two }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR7 {{ cr.two }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR11 ;;
    MULT.VE LR7 {{ cr.boost }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR10 ;;
channel_{{ ds }}:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR7 ;;
    LD.MULT R0 LR10 {{ cr.inv }} ;;
    MULT.RC.VV LR7 R0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ sentinel('CR1') }} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR4 ;;
    LD.MULT R0 LR11 {{ cr.inv }} ;;
    MULT.RC.VV LR7 R0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.inv }} LR15 ;;
    MULT.RC.VV LR7 R0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR15 {{ cr.huge }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    ADD LR0 LR0 {{ lr.plane_rows }} ;;
    BLT.S LR0 LR5 channel_{{ ds }} ;;
    INC LR3 1 ; INC LR9 1 ; INC LR2 1 ;;
{% endmacro %}
    {{ load_lut(cr.lut_exp2) }}
    MULT.EE LR7 CR0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.inv }} ; INC LR8 128 ;;
    SET LR15 LR8 ; SET LR4 CR1 ; SET LR10 CR1 ;;
    DEC LR1 1 ;;
    INC LR10 1 ; SET LR11 CR1 ;;
    INC LR11 2 ;;
    {{ load_lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ;;
batch:
    SET LR2 CR0 ;;
height:
    {{ spatial_row(cr.tail) }}
    BLT.S LR2 {{ lr.plane_rows }} height ;;
    SUB LR9 LR9 {{ lr.plane_rows }} ;;
    ADD LR9 LR9 {{ lr.batch_rows }} ;;
    BLT.S LR9 {{ lr.total_rows }} batch ;;
    HALT ;;
