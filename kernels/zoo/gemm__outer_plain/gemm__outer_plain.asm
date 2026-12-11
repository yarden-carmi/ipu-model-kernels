{# Accumulate a channel dot into each spatial/output-channel lane. #}
{% macro dot_chunk() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; SET LR15 CR0 ;;
yloop:
    SET LR9 CR0 ; SET LR14 LR11 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
group:
    SET LR8 CR0 ; SET LR12 LR14 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ; INC LR13 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
channel:
    SET LR2 LR3 ; SET LR7 CR0 ;;
    DEC LR2 1 ;;
pixel:
    SET LR4 LR12 ;;
    DEC LR4 1 ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot_chunk() }}
{% endfor %}
    INC LR1 1 ; INC LR7 1 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR1 LR6 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR1 CR0 ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ; INC LR13 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
no_store:
    BLT.S LR7 LR10 pixel ;;
    ADD LR12 LR12 {{ cr.weight_step }} ; INC LR8 1 ; SET LR6 CR0 ;;
    INC LR6 4 ;;
    BLT.S LR8 LR6 channel ;;
{% if (4 * out0_d3) % 128 != 0 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% else %}
    DEC LR13 1 ;;
{% endif %}
    ADD LR14 LR14 {{ cr.group_step }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.groups }} group ;;
    ADD LR3 LR3 {{ cr.spatial_step }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.total_y }} yloop ;;
    HALT ;;
