{% macro group(label, pixels, ds) %}
    SET LR10 CR0 ; SET LR12 LR9 ;;
{{ label }}_pixel:
    SET LR5 LR4 ; SET LR2 LR12 ; SET LR6 CR0 ;;
    DEC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.full }}.L ;;
{{ label }}_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.full }}.L ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.full }}.L ; INC LR2 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.chunks }} {{ label }}_chunk ;;
    ADD LR12 LR12 {{ cr.pitch }} ; INC LR10 1 ;;
    BLT.S LR10 {{ pixels }} {{ label }}_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR9 LR12 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; DEC LR13 1 ;;
channel:
    SET LR15 CR0 ; SET LR8 CR0 ;;
batch:
    SET LR9 LR8 ; SET LR7 CR0 ;;
{% if in0_d2 // (128 // in0_d3) %}
full_group:
    {{ group('full', 'LR11', cr.group_ds) }}
    INC LR7 1 ;;
    BLT.S LR7 LR1 full_group ;;
{% endif %}
{% if in0_d2 % (128 // in0_d3) %}
    {{ group('last', cr.last_limit, cr.last_ds) }}
{% endif %}
    ADD LR8 LR8 {{ cr.batch_pitch }} ; INC LR15 1 ;;
    BLT.S LR15 LR3 batch ;;
    ADD LR4 LR4 {{ cr.weight_pitch }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.channels }} channel ;;
    HALT ;;
