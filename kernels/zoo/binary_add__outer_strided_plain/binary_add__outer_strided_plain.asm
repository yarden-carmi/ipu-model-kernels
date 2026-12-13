{% macro reduce_index(tag) %}
    SET LR3 CR0 ; SET LR4 LR6 ;;
{% for i in range(2) %}
    BLT.S LR2 {{ cr.lanes }} {{ tag }}_reduced ;;
    SUB LR2 LR2 {{ cr.lanes }} ; INC LR3 1 ; ADD LR4 LR4 {{ lr.input_step }} ;;
{% endfor %}
{{ tag }}_reduce:
    BLT.S LR2 {{ cr.lanes }} {{ tag }}_reduced ;;
    SUB LR2 LR2 {{ cr.lanes }} ; INC LR3 1 ; ADD LR4 LR4 {{ lr.input_step }} ; BEQ CR0 CR0 {{ tag }}_reduce ;;
{{ tag }}_reduced:
{% endmacro %}
{% macro stores() %}
    SET LR10 LR7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 {{ cr.out_step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    ADD LR10 LR10 {{ cr.out_step }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% endmacro %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR6 CR0 ;;
column:
    SET LR1 CR0 ; SET LR9 LR5 ;;
gather_copy:
    SET LR2 LR9 ;;
    {{ reduce_index('copy') }}
    LD.MULT R0 LR4 {{ cr.in2 }} ; SET LR8 LR1 ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR1 1 ; ADD LR9 LR9 {{ lr.channel_count }} ; BLT.S LR1 {{ cr.last_lane }} gather_copy ;;
    {{ stores() }}
    INC LR7 1 ; SET LR1 CR0 ; SET LR9 LR5 ;;
gather_add:
    SET LR2 LR9 ;;
    {{ reduce_index('first') }}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR8 LR1 ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; INC LR1 1 ; ADD LR9 LR9 {{ lr.channel_count }} ; BLT.S LR1 {{ cr.last_lane }} gather_add ;;
    {{ stores() }}
    INC LR7 1 ; INC LR6 1 ; BLT.S LR6 {{ lr.last_width }} column ;;
    ADD LR7 LR7 {{ lr.skip }} ; INC LR5 1 ; BLT.S LR5 {{ lr.last_channel }} channel ;;
    HALT ;;
