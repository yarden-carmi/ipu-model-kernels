{% macro row(ds) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR10 128 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR10 ;;
    MULT.RC.VE LR11 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR8 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.step }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; DEC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ; SET LR3 LR1 ;;
    SET LR10 CR0 ;;
    INC LR1 1 ;;
{% endmacro %}
{% macro plane(label) %}
    SET LR4 CR0 ; SET LR1 LR5 ;;
channel_{{ label }}:
    SET LR3 LR1 ;;
    SET LR9 CR0 ;;
    BEQ LR12 CR0 last_{{ label }} ;;
chunk_{{ label }}:
    {{ row(cr.full) }}
    INC LR9 1 ;;
    BLT.S LR9 LR12 chunk_{{ label }} ;;
last_{{ label }}:
    BLT.S LR9 LR13 final_{{ label }} ;;
    SET LR1 LR3 ;;
final_{{ label }}:
    {{ row(cr.tail) }}
    ADD LR5 LR5 {{ cr.channel_stride }} ; INC LR4 1 ;;
    SET LR1 LR5 ;;
    BLT.S LR4 {{ cr.channels }} channel_{{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR6 CR0 ;;
    INC LR11 127 ;;
    SET LR5 CR0 ;;
    {{ plane('top') }}
    SET LR7 CR0 ; SET LR6 CR0 ;;
height_loop:
    SET LR5 LR6 ;;
    {{ plane('middle') }}
    ADD LR6 LR6 LR13 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.height }} height_loop ;;
    SET LR5 CR0 ;;
    {{ plane('bottom') }}
    HALT ;;
