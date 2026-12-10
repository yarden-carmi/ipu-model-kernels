{% macro gather(label) %}
    SET LR12 LR4 ; SET LR7 LR2 ;;
normalize_{{ label }}:
    BLT.S LR12 LR9 ready_{{ label }} ;;
    SUB LR12 LR12 LR9 ; INC LR7 1 ; B normalize_{{ label }} ;;
ready_{{ label }}:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    SET LR13 CR0 ; SET LR7 LR12 ; SET LR12 CR0 ;;
    ADDB LRD12 LR7 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD10 7 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.scalar_last }} scale_loop ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR2 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 1 ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR5 1 ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR4 LR8 row ;;
    ADD LR2 LR2 LR9 ;;
    BLT.S LR2 LR6 batch ;;
    HALT ;;
