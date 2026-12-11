# LR0:LR1 are the input row and lane at height zero for this width.
# LR2:LR3 walk down the height; LR4 is the destination lane.
{% macro advance(row, lane, rows, lanes, tag) %}
    ADD {{ row }} {{ row }} {{ rows }} ; ADD {{ lane }} {{ lane }} {{ lanes }} ;;
    BLT.S {{ lane }} {{ cr.lanes }} {{ tag }}_ready ;;
    SUB {{ lane }} {{ lane }} {{ cr.lanes }} ; INC {{ row }} 1 ;;
{{ tag }}_ready:
{% endmacro %}

{% macro gather(tag, last, ds) %}
    SET LR4 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{{ tag }}_element:
    MULT.EE LR3 CR1 0 LR8 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; BEQ LR4 {{ last }} {{ tag }}_store ;;
    {{ advance('LR2', 'LR3', cr.stride_rows, cr.stride_lanes, tag) }}
    INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ CR0 CR0 {{ tag }}_element ;;
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
width:
    SET LR2 LR0 ; SET LR3 LR1 ;;
    {{ gather('first', 'LR9', cr.first_ds) }}
    BEQ {{ cr.has_second }} CR0 line_done ;;
    {{ advance('LR2', 'LR3', cr.stride_rows, cr.stride_lanes, 'second_start') }}
    {{ gather('second', 'LR10', cr.second_ds) }}
line_done:
    BEQ LR6 {{ cr.width_last }} channel_done ; INC LR6 1 ;;
    {{ advance('LR0', 'LR1', 'CR0', 'CR1', 'width_next') }}
    BEQ CR0 CR0 width ;;
channel_done:
    BEQ LR7 LR11 done ; SET LR6 CR0 ; INC LR7 1 ;;
    {{ advance('LR0', 'LR1', cr.skip_rows, cr.skip_lanes, 'channel_next') }}
    BEQ CR0 CR0 width ;;
done:
    HALT ;;
