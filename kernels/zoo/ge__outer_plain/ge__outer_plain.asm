{% macro row(ds, border=false) %}
    {% if not border %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR10 ;;
    MULT.RC.VE LR11 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR8 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.step }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; DEC LR8 1 ;;
    {% endif %}
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD{% if border %}.FIRST{% endif %} ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 {% if not border %}; SET LR3 LR1{% endif %} ;;
    {% if not border %}INC LR1 1 ;;{% endif %}
{% endmacro %}
{% macro border(label) %}
    SET LR9 CR0 ;;
    BEQ LR12 CR0 border_tail_{{ label }} ;;
border_{{ label }}:
    {{ row(cr.full, true) }}
    INC LR9 1 ;;
    BLT.S LR9 LR12 border_{{ label }} ;;
border_tail_{{ label }}:
    {{ row(cr.tail, true) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR1 CR0 ; SET LR4 CR0 ;;
channel:
    {{ border('top') }}
    SET LR7 CR0 ;;
column_loop:
    SET LR3 LR1 ;;
    SET LR9 CR0 ;;
    BEQ LR12 CR0 last_chunk ;;
chunk:
    {{ row(cr.full) }}
    INC LR9 1 ;;
    BLT.S LR9 LR12 chunk ;;
last_chunk:
    {# Pad can create one output chunk with no corresponding input chunk. #}
    BLT.S LR9 LR13 final_chunk ;;
    SET LR1 LR3 ;;
final_chunk:
    {{ row(cr.tail) }}
    INC LR7 1 ; ADD LR1 LR1 {{ cr.in_skip }} ;;
    BLT.S LR7 {{ cr.columns }} column_loop ;;
    {{ border('bottom') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
