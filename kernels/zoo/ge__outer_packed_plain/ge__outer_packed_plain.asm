{% macro row(ds, border=false, advance='') %}
    {% if not border %}
    {# Complement the gate before applying either payload: no a + (b-a) cancellation. #}
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ; LD.MULT R0 LR0 {{ cr.step }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.SUB ; LD.MULT R0 LR8 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.step }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; DEC LR8 2 ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.step }} LR0 ;;
    {% endif %}
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD{% if border %}.FIRST{% endif %} ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 {{ advance }} ;;
{% endmacro %}

{% macro counter(reg, n) %}
    SET {{ reg }} CR0 ;;
    {% for digit in ('%x' % n) %}
    {% if not loop.first %}
    {% for bit in range(4) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% endfor %}
    {% endif %}
    INC {{ reg }} {{ digit | int(base=16) }} ;;
    {% endfor %}
{% endmacro %}

{% macro border(tag) %}
    {% if outchunks > 1 %}
    {{ counter('LR9', outchunks - 1) }}
border_{{ tag }}:
    {{ row(cr.full ~ '.L', true, '; DEC LR9 1 ; BNE LR9 CR1 border_' ~ tag) }}
    {% endif %}
    {{ row(cr.one ~ '.H', true) }}
{% endmacro %}

{% macro gather_word(ahead, branch='') %}
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR1 LR1 {{ cr.pitch }} {% if ahead %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {{ branch }} ;;
{% endmacro %}

{% macro interior(tag, start, count, ds) %}
    {% if count > 0 %}
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR6 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if start == 0 %}; DEC LR4 1{% endif %}{% if count > 2 %}; INC LR5 {{ start + count - 3 }}{% endif %} ;;
    {% if count > 1 %}
gather_{{ tag }}:
    {{ gather_word(true, '; BLT.S LR4 LR5 gather_' ~ tag if count > 2 else '') }}
    {% endif %}
    {{ gather_word(false) }}
    {{ row(ds) }}
    {% else %}
    {{ row(ds, true) }}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR3 LR12 ; SET LR10 CR0 ; SET LR14 {{ cr.channels }} ;;
plane:
    SET LR11 LR3 ; SET LR6 LR10 ;;
    SET LR13 CR0 ;;
    INC LR13 4 ;;
    {{ counter('LR7', in0_d2) }}
    {{ border('top') }}
height:
    SET LR1 LR11 ;;
    {{ interior('first', 1, [in0_d3, 127] | min, ((cr.full ~ '.L') if outchunks > 1 else (cr.one ~ '.H'))) }}
    {% if outchunks > 2 %}
    {{ counter('LR9', outchunks - 2) }}
middle:
    {{ interior('middle', 0, 128, cr.full ~ '.L') }}
    DEC LR9 1 ; BNE LR9 CR1 middle ;;
    {% endif %}
    {% if outchunks > 1 %}
    {{ interior('last', 0, in0_d3 - 127 - (outchunks - 2) * 128, cr.one ~ '.H') }}
    {% endif %}
    DEC LR7 1 ; BEQ LR7 CR1 bottom ;;
    DEC LR13 1 ; BEQ LR13 CR1 next_group ;;
    ADD LR6 LR6 {{ cr.channels }} ;;
    SET LR5 CR0 ;;
    INC LR5 128 ;;
slot_carry:
    BLT.S LR6 LR5 height ;;
    DEC LR6 128 ; INC LR11 1 ; B slot_carry ;;
next_group:
    SET LR6 LR10 ; INC LR13 4 ;;
    {# Recover the first row of the next group from the current slot's row. #}
    INC LR11 {{ group - (3 * in0_d1 // 128) }} ;;
    {% if (3 * in0_d1) % 128 %}
    SET LR5 CR0 ;;
    INC LR5 {{ 128 - ((3 * in0_d1) % 128) }} ;;
    BLT.S LR10 LR5 height ;;
    DEC LR11 1 ;;
    {% endif %}
    B height ;;
bottom:
    {{ border('bottom') }}
    DEC LR14 1 ; BEQ LR14 CR1 next_batch ;;
    INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 plane ;;
    INC LR3 1 ; B plane ;;
next_batch:
    ADD LR12 LR12 {{ cr.batchstride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
