{% if in0_d2 < 128 %}
# Input channel rows are padded, but the output packs several into one row.
# Shift each input into its output partition, with zero coefficients elsewhere.
{% set partitions = 128 // in0_d2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR11 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
packed_row:
{% for i in range(partitions) %}
    SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR1 ;;
    INC LR3 {{ 128 - i * in0_d2 }} ; INC LR4 {{ i }} ; INC LR11 1 ;;
    LD.MULT R0 LR4 {{ cr.c0 }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %} ; LD.MULT R0 LR4 {{ cr.c2 }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endfor %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.total_rows }} packed_row ;;
    HALT ;;
{% else %}
# Each physical row has the same element order on input and output.
# Hold one channel chunk's affine vectors across all spatial positions and batches.
{% macro finish(load, branch) %}
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {% if load %}LD.MULT R0 LR11 {{ cr.in0 }} ; {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if branch %}BEQ CR0 CR0 row ; {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 {{ cr.total_rows }} ;;
    INC LR2 128 ; SUB LR7 LR7 {{ cr.blocks }} ; SET LR6 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR11 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR10 LR11 ; ADD LR11 LR11 {{ cr.blocks }} ; BGE.S LR11 LR7 tail ;;
    {{ finish(true, true) }}
tail:
    {{ finish(false, false) }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} chunk ;;
    HALT ;;
{% endif %}
