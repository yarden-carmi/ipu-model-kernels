{# Keep a padding lane for the scratch-row sentinel. #}
{% macro sentinel() %}
    MULT.VE LR2 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR2 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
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
    MULT.RC.VE LR7 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; SUB LR5 LR5 {{ lr.plane_rows }} ; SET LR11 CR1 ;;
    MULT.RC.VE LR7 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in1 }}.L {{ cr.inv }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.inv }} ;;
    MULT.VE LR2 CR1 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR7 {{ cr.huge }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ;;
    {{ sentinel() }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.inv }} ;;
    MULT.RC.VE LR7 {{ cr.two }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR11 2 ;;
    MULT.VE LR7 {{ cr.two }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR11 ;;
    MULT.VE LR7 {{ cr.boost }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.inv }} LR6 ;;
    LD.MULT.CYCLIC LR11 {{ cr.inv }} LR8 ;;
channel:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR11 LR0 ;;
    MULT.RC.VV LR6 R0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ sentinel() }} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR4 ;;
    MULT.RC.VV LR8 R0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.inv }} LR2 ;;
    MULT.RC.VV LR8 R0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 {{ cr.huge }} 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADD LR0 LR0 {{ lr.plane_rows }} ; BLT.S LR0 LR5 channel ;;
    INC LR3 1 ; INC LR9 1 ;;
{% endmacro %}
    {{ load_lut(cr.lut_exp2) }}
    MULT.EE LR7 CR0 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inv }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.inv }} ; INC LR2 128 ;;
    SET LR6 LR2 ; SET LR4 CR1 ; SET LR10 CR1 ;;
    DEC LR1 1 ; INC LR10 1 ; INC LR6 128 ;;
    SET LR8 LR6 ;;
    INC LR8 128 ;;
    {{ load_lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ;;
batch:
    ADD LR15 LR9 {{ lr.plane_rows }} ;;
tile:
    {{ spatial_row(cr.tile) }}
    BLT.S LR9 LR15 tile ;;
    SUB LR9 LR9 {{ lr.plane_rows }} ;;
    ADD LR9 LR9 {{ lr.batch_rows }} ;;
    BLT.S LR9 {{ lr.total_rows }} batch ;;
    HALT ;;
