{% macro group(label, count, ds) %}
    SET LR10 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR12 {{ count - 1 }} ;;
{{ label }}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; ADD LR9 LR9 {{ cr.blocks }} ; INC LR10 1 ;;
    MULT.RC.VE LR2 LR14 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; BLT.S LR10 LR12 {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ; INC LR3 128 ; SET LR8 CR0 ;;
    INC LR3 128 ;;
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for batch in range(in0_d0) %}
    SET LR6 CR0 ; SET LR14 CR0 ; SET LR1 CR0 ;;
channel_{{ batch }}:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR3 ; ADD LR9 LR8 LR1 ; SET LR13 CR0 ;;
height_{{ batch }}:
{% for chunk in range(out0_d3 // 128) %}
    {{ group('full_' ~ batch ~ '_' ~ chunk, 128, cr.active) }}
{% endfor %}
{% if out0_d3 % 128 %}
    {{ group('tail_' ~ batch, out0_d3 % 128, cr.tail) }}
{% endif %}
    INC LR13 1 ;;
    BLT.S LR13 LR5 height_{{ batch }} ;;
    INC LR6 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.pixels }} channel_nowrap_{{ batch }} ;;
    SET LR14 CR0 ; INC LR1 1 ;;
channel_nowrap_{{ batch }}:
    BLT.S LR6 LR4 channel_{{ batch }} ;;
{% if not loop.last %}
    ADD LR8 LR8 LR15 ;;
{% endif %}
{% endfor %}
    HALT ;;
