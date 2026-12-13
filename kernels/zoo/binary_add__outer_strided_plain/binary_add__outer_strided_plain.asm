{% macro gather(tag, copy) %}
    SET LR2 LR5 ; SET LR4 LR6 ; DEC LR1 1 ;;
{{ tag }}_index:
    BLT.S LR2 {{ cr.lanes }} {{ tag }}_reduced ;;
    SUB LR2 LR2 {{ cr.lanes }} ; ADD LR4 LR4 {{ lr.input_step }} ; BEQ CR0 CR0 {{ tag }}_index ;;
{{ tag }}_reduced:
{% if copy %}
    LD.MULT R0 LR4 {{ cr.in2 }} ; INC LR1 1 ; SET LR9 LR2 ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; ADD LR2 LR2 {{ lr.channel_count }} ; BLT.S LR1 {{ cr.last_lane }} {{ tag }}_index ;;
{% else %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR1 1 ; SET LR9 LR2 ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ; ADD LR2 LR2 {{ lr.channel_count }} ; BLT.S LR1 {{ cr.last_lane }} {{ tag }}_index ;;
{% endif %}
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
    # Carry the source row and lane forward instead of dividing a flat index per output lane.
    SET LR1 CR0 ;;
    {{ gather('copy', true) }}
    {{ stores() }}
    INC LR7 1 ; SET LR1 CR0 ;;
    {{ gather('sum', false) }}
    {{ stores() }}
    INC LR7 1 ; INC LR6 1 ; BLT.S LR6 {{ lr.last_width }} column ;;
    ADD LR7 LR7 {{ lr.skip }} ; INC LR5 1 ; BLT.S LR5 {{ lr.last_channel }} channel ;;
    HALT ;;
