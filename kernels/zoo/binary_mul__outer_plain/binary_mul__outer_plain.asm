{% set qi = cr.qf_in0 ~ '.L' %}
{% set one = cr.gather ~ '.L' %}
{% set full = cr.store_ds ~ '.L' %}
{% set qb = cr.qf_c1 ~ '.L' %}
{# Seed a width row with the channel's bias. Each scalar reduction reads
   one product lane and accumulates it directly at the pixel's output lane. #}
{% macro output_row(name, limit, ds, multiple, branch) %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; SET LR9 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; DEC LR9 1 ;;
{% if multiple %}
{{ name }}_pixel:
    MULT.RC.VE LR0 LR5 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ one }} ; INC LR9 1 ;;
    MULT.RC.VE LR1 LR5 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ one }} ; ADD LR8 LR8 {{ cr.blocks }} ; LD.MULT R0 LR8 {{ cr.in0 }} ; BLT.S LR9 {{ limit }} {{ name }}_pixel ;;
{% endif %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ one }} ; INC LR9 1 ;;
    MULT.RC.VE LR1 LR5 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ one }} ; ADD LR8 LR8 {{ cr.blocks }} ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; {{ branch }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    INC LR2 255 ; INC LR3 255 ; INC LR10 126 ;;
    INC LR2 1 ; INC LR3 129 ; SET LR7 CR0 ;;
    DEC LR7 1 ; SET LR14 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
    {# Constants stay resident for the entire channel plane. #}
    LD.MULT.CYCLIC LR4 {{ cr.c0 }} LR0 ; ADD LR8 LR15 LR6 ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR4 {{ cr.c3 }} LR3 ;;
scanline:
{% if in0_d3 > 128 %}
    SET LR12 CR0 ;;
full_row:
    {{ output_row('full', 'LR10', full, true, 'INC LR12 1 ; BLT.S LR12 ' ~ cr.spatial ~ '.L full_row') }}
{% endif %}
    {{ output_row('tail', cr.gather ~ '.H', cr.store_ds ~ '.H', in0_d3 % 128 != 1, 'INC LR13 1 ; BLT.S LR13 ' ~ cr.spatial ~ '.H scanline') }}
    BLT.S LR4 {{ cr.outer }}.L next_channel ;;
    SUB LR15 LR8 LR6 ; INC LR14 1 ; BLT.S LR14 {{ cr.outer }}.H batch ;;
    HALT ;;
next_channel:
    INC LR4 1 ; INC LR5 1 ;;
    BNE LR5 LR1 channel ;;
    SET LR5 CR0 ; INC LR6 1 ; B channel ;;
