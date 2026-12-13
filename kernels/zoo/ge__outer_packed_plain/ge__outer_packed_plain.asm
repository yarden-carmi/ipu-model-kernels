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

{% macro border(tag, height) %}
    {{ counter('LR7', height * tiles) }}
border_{{ tag }}:
    {{ row(cr.full ~ '.L', true, '; DEC LR7 1 ; BNE LR7 CR1 border_' ~ tag) }}
{% endmacro %}

{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR0 ;;
{% endmacro %}

{% macro pixels(tag, valid, count=in0_d1) %}
    {% if not valid %}
    {{ counter('LR7', count) }}
    {% else %}
    SET LR7 {{ cr.channels }} ; SET LR1 LR3 ; SET LR6 LR10 ;;
    {% endif %}
pixels_{{ tag }}:
    {% if valid %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    INC LR4 1 ; INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 check_{{ tag }} ;;
    INC LR1 1 ;;
    {% else %}
    INC LR4 1 ;;
    {% endif %}
check_{{ tag }}:
    BNE LR4 LR5 more_{{ tag }} ;;
    {{ row(cr.full ~ '.L') }}
    {{ clear() }}
more_{{ tag }}:
    DEC LR7 1 ; BNE LR7 CR1 pixels_{{ tag }} ;;
{% endmacro %}

{# A partial packed group has zero lanes at its end, not between its slots. #}
{% macro end_slot(tag) %}
    {% if in0_d1 % 32 %}
    INC.MODP2 LR9 CR1 2 ;;
    BNE LR9 CR0 end_slot_{{ tag }} ;;
    {{ row(cr.full ~ '.L') }}
    {{ clear() }}
end_slot_{{ tag }}:
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
{% if in0_d1 % 128 == 0 %}
    {{ counter('LR10', tiles) }}
batch:
    SET LR11 LR12 ;;
    {{ border('left', outheight) }}
    {{ counter('LR13', in0_d3) }}
width:
    SET LR3 LR11 ;;
    {{ border('top', 1) }}
    {{ counter('LR14', in0_d2) }}
height:
    SET LR1 LR3 ;;
    {{ counter('LR9', tiles) }}
channel_tile:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    {{ row(cr.full ~ '.L', false, '; DEC LR9 1 ; BNE LR9 CR1 channel_tile') }}
    ADD LR3 LR3 {{ cr.pitch }} ; DEC LR14 1 ; BNE LR14 CR1 height ;;
    {{ border('bottom', outheight - in0_d2 - 1) }}
    ADD LR11 LR11 LR10 ; DEC LR13 1 ; BNE LR13 CR1 width ;;
    {{ border('right', outheight) }}
    ADD LR12 LR12 {{ cr.batchstride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
{% else %}
    SET LR5 CR0 ;;
    INC LR5 128 ;;
    {{ clear() }}
batch:
    SET LR11 LR12 ; SET LR10 CR0 ;;
    {{ pixels('left', false, outheight * outgroup * 32) }}
    {{ counter('LR13', in0_d3) }}
width:
    SET LR3 LR11 ; SET LR9 CR1 ;;
    {{ pixels('top', false) }}
    {{ counter('LR14', in0_d2) }}
height:
    {{ pixels('inner', true) }}
    {{ end_slot('inner') }}
    ADD LR3 LR3 {{ cr.pitch }} ; DEC LR14 1 ; BNE LR14 CR1 height ;;
    {% if in0_d1 % 32 %}
    {{ counter('LR14', outheight - in0_d2 - 1) }}
bottom_slots:
    {{ pixels('bottom', false) }}
    {{ end_slot('bottom') }}
    DEC LR14 1 ; BNE LR14 CR1 bottom_slots ;;
    {% else %}
    {{ pixels('bottom', false, (outheight - in0_d2 - 1) * in0_d1) }}
    {% endif %}
    BNE LR10 CR0 even_x ;;
    {{ counter('LR6', in0_d1 // 128) }}
    ADD LR11 LR11 LR6 ; INC LR10 {{ in0_d1 % 128 }} ; B next_x ;;
even_x:
    {{ counter('LR6', ingroup - in0_d1 // 128) }}
    ADD LR11 LR11 LR6 ; SET LR10 CR0 ;;
next_x:
    DEC LR13 1 ; BNE LR13 CR1 width ;;
    {{ pixels('right', false, outheight * outgroup * 32) }}
    ADD LR12 LR12 {{ cr.batchstride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
{% endif %}
    HALT ;;
