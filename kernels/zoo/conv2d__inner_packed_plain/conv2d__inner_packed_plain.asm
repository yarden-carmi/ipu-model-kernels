{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro stage_part() %}
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ;;
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ qi }} ; ACC.RESHAPE LRD2 LRD4 0 ;;
    ADDBI LRD2 8 ; ADDBI LRD4 8 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ qi }} {{ cr.stage }} LR6 ;;
    INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
channel:
    LD.MULT R0 LR14 {{ cr.weights }} ; SET LR6 {{ cr.weight_rows }} ;;
    INC LR14 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ qi }} {{ cr.stage }} LR6 ;;
    SET LR6 CR0 ;;
stage_rows:
    LD.MULT R0 LR14 {{ cr.weights }} ; SET LR2 {{ cr.idx_lo }} ; SET LR3 {{ cr.idx_hi }} ;;
    INC LR14 1 ;;
{% for i in range(4) %}{{ stage_part() }}{% endfor %}
    BLT.S LR6 {{ cr.weight_rows }} stage_rows ;;
    SET LR6 {{ cr.weight_rows }} ;;
    LD.MULT R0 LR6 {{ cr.stage }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR1 ;;
    SET LR11 CR0 ;;
pixel_y:
    SET LR10 CR0 ;;
pixel_x:
    SET LR13 LR2 ; SET LR6 CR0 ; SET LR12 CR0 ;;
input_channel:
    SET LR4 LR13 ; SET LR5 LR3 ; SET LR7 CR0 ;;
    LD.MULT R0 LR6 {{ cr.stage }} ;;
kernel_y:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.ds_pair }}.L {{ qi }} ; AGG.SUM LR8 {{ cr.ds_pair }}.L ; LD.MULT R0 LR6 {{ cr.stage }} ; INC LR6 1 ; INC LR7 1 ;;
    INC LR4 {{ in0_d3 // 128 }} ; INC LR5 {{ in0_d3 % 128 }} ;;
    BLT.S LR5 LR15 no_wrap_y ;;
    DEC LR5 128 ; INC LR4 1 ;;
no_wrap_y:
    BLT.S LR7 {{ cr.limits }}.L kernel_y ;;
    ADD LR13 LR13 {{ cr.plane }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.limits }}.H input_channel ;;
    INC LR8 1 ; INC LR10 1 ; INC LR3 {{ stride }} ;;
    BLT.S LR3 LR15 no_wrap_x ;;
    DEC LR3 128 ; INC LR2 1 ;;
no_wrap_x:
    BLT.S LR10 {{ cr.spatial }}.L pixel_x ;;
    INC LR11 1 ;;
    INC LR2 {{ ((stride - 1) * in0_d3) // 128 }} ; INC LR3 {{ ((stride - 1) * in0_d3) % 128 }} ;;
    BLT.S LR3 LR15 no_wrap_row ;;
    DEC LR3 128 ; INC LR2 1 ;;
no_wrap_row:
    BLT.S LR11 {{ cr.spatial }}.H pixel_y ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.out0_d2 }} channel ;;
    HALT ;;
