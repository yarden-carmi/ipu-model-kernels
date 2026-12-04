{# Each copied key segment comes from a single physical input row, so its
   quantized values retain that row's scale; do not mix two source rows. #}
{% macro pack_segment(segment) %}
    SET LR11 LR7 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 LR9 ;;
    LD.MULT R0 LR14 {{ cr.in1 }} ;;
pack_{{ segment }}:
    BLT.S LR11 {{ cr.limit }}.L pack_nowrap_{{ segment }} ;;
    DEC LR11 128 ; INC LR14 1 ; SET LR13 CR1 ;;
    LD.MULT R0 LR14 {{ cr.in1 }} ;;
pack_nowrap_{{ segment }}:
    {% if segment == 0 %} BNE LR13 CR0 pack_zero_{{ segment }} ;; {% else %} BEQ LR13 CR0 pack_zero_{{ segment }} ;; {% endif %}
    MULT.EE LR11 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR12 {{ cr.ones }}.L ; B pack_next_{{ segment }} ;;
pack_zero_{{ segment }}:
    MULT.EE LR11 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR12 {{ cr.ones }}.L ;;
pack_next_{{ segment }}:
    INC LR11 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.sizes }}.L pack_{{ segment }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR10 ;;
    INC LR10 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
outer:
    SET LR2 CR0 ; SET LR6 LR4 ; SET LR7 {{ cr.start }}.L ;;
    ADD LR6 LR6 {{ cr.start }}.H ;;
head:
    SET LR8 {{ cr.sizes }}.H ; SET LR9 LR6 ; SET LR10 CR0 ;;
pack_column:
    {{ pack_segment(0) }}
    {{ pack_segment(1) }}
    ADD LR9 LR9 {{ cr.strides }}.L ; DEC LR8 1 ; BNE LR8 CR1 pack_column ;;
    ADD LR11 LR3 LR2 ; SET LR8 {{ lr.counts }} ;;
row:
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR9 {{ cr.sizes }}.H ; SET LR10 CR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ;;
dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.ds }}.L ; LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; DEC LR9 1 ;;
    INC LR12 1 ;;
    BEQ LR9 CR0 row_last ;;
    BLT.S LR12 {{ cr.limit }}.L dot ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ones }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR12 CR0 ; B dot ;;
row_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR11 LR11 {{ cr.limit }}.H ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    ADD LR7 LR7 {{ cr.sizes }}.L ; INC LR2 1 ;;
    BLT.S LR7 {{ cr.limit }}.L head_nowrap ;;
    DEC LR7 128 ; INC LR6 1 ;;
head_nowrap:
    BLT.S LR2 {{ cr.limit }}.H head ;;
    ADD LR3 LR3 {{ cr.strides }}.H ; ADD LR4 LR4 {{ cr.outerstep }}.L ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.outerstep }}.H outer ;;
    HALT ;;
