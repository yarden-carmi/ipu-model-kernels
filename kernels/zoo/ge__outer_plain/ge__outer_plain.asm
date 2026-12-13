{% macro row(ds, border=false) %}
    {% if not border %}
    {# Complement the gate before applying either payload: no a + (b-a) cancellation. #}
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ; LD.MULT R0 LR0 {{ cr.step }} ; SET LR4 CR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.SUB ; LD.MULT R0 LR8 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR4 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.step }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; DEC LR8 2 ; LD.MULT.CYCLIC LR4 {{ cr.gate }} LR0 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.step }} LR0 ;;
    {% endif %}
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD{% if border %}.FIRST{% endif %} ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ;;
{% endmacro %}

{% macro gather_word(advance, branch='') %}
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.one_tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_tail }}.L ; INC LR4 1 ; ADD LR1 LR1 {{ cr.groups }} {% if advance %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {{ branch }} ;;
{% endmacro %}
{% macro interior(tag, start, count, ds) %}
    {% if count > 0 %}
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {# Clear border lanes before placing one signed comparison product per column. #}
    MULT.EE LR6 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if start == 0 %}; DEC LR4 1{% endif %}{% if count > 2 %}; INC LR5 {{ start + count - 3 }}{% endif %} ;;
    {% if count > 1 %}
gather_{{tag}}:
    {{ gather_word(true, '; BLT.S LR4 LR5 gather_' ~ tag if count > 2 else '') }}
    {% endif %}
    {{ gather_word(false) }}
    {{ row(ds) }}
    {% else %}
    {{ row(ds, true) }}
    {% endif %}
{% endmacro %}
{% macro border(tag) %}
    {% if outchunks > 1 %}
    SET LR9 CR0 ;;
    INC LR9 {{ outchunks - 1 }} ;;
border_{{tag}}:
    {{ row(cr.full ~ '.L', true) }}
    DEC LR9 1 ;;
    BLT.S CR0 LR9 border_{{tag}} ;;
    {% endif %}
    {{ row(cr.one_tail ~ '.H', true) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
batch:
    SET LR6 CR0 ; SET LR10 {{ cr.channels }} ;;
plane:
    SET LR1 LR3 ; SET LR7 {{ cr.height }} ;;
    {{ border('top') }}
height_loop:
    {{ interior('first', 1, [in0_d3, 127] | min, (cr.full ~ '.L') if outchunks > 1 else (cr.one_tail ~ '.H')) }}
    {% if outchunks > 2 %}
    SET LR9 CR0 ;;
    INC LR9 {{ outchunks - 2 }} ;;
middle:
    {{ interior('middle', 0, 128, cr.full ~ '.L') }}
    DEC LR9 1 ;;
    BLT.S CR0 LR9 middle ;;
    {% endif %}
    {% if outchunks > 1 %}
    {{ interior('last', 0, in0_d3 - 127 - (outchunks - 2) * 128, cr.one_tail ~ '.H') }}
    {% endif %}
    DEC LR7 1 ;;
    BLT.S CR0 LR7 height_loop ;;
    {{ border('bottom') }}
    DEC LR10 1 ; INC LR6 1 ;;
    BEQ LR10 CR0 next_batch ;;
    BLT.S LR6 LR11 plane ;;
    INC LR3 1 ; SET LR6 CR0 ; B plane ;;
next_batch:
    ADD LR3 LR3 LR14 ; BLT.S LR2 LR15 batch ;;
    HALT ;;
