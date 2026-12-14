{% macro row(border=false) %}
    {% if not border %}
    {# Complement the gate before applying either split payload. #}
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
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ;;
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

{% macro gather(odd, next='', branch='') %}
    MULT.EE {{ 'LR7' if odd else 'LR6' }} {{ cr.gain }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 {% if odd %}; ADD LR1 LR1 {{ cr.ingroup }} ; ADD LR3 LR3 {{ cr.ingroup }}{% endif %} {{ next }} {{ branch }} ;;
{% endmacro %}

{% macro span(chunk, slot, lo, hi) %}
    {% set tag = chunk ~ '_' ~ slot %}
    SET LR12 LR9 ;;
    {% if slot %} INC LR12 {{ slot }} ;; {% endif %}
    BEQ LR12 CR0 skip_{{ tag }} ;;
    BLT.S LR12 LR14 read_{{ tag }} ;;
    B skip_{{ tag }} ;;
read_{{ tag }}:
    {% set x = lo - slot * out0_d3 - 1 %}
    {% set pairs = (hi - lo - x % 2) // 2 %}
    {% set tail = (hi - lo - x % 2) % 2 %}
    {{ counter('LR4', lo - chunk * 128) }}
    DEC LR4 1 ; LD.MULT R0 {{ 'LR3' if x % 2 else 'LR1' }} {{ cr.in0 }} ;;
    {% if x % 2 %}
    {{ gather(true, '; LD.MULT R0 LR1 ' ~ cr.in0 if pairs or tail else '') }}
    {% endif %}
    {% if pairs %}
    SET LR12 CR0 ;;
    INC LR12 {{ pairs }} ;;
pairs_{{ tag }}:
    {{ gather(false, '; LD.MULT R0 LR3 ' ~ cr.in0, '; DEC LR12 1') }}
    {{ gather(true, '; LD.MULT R0 LR1 ' ~ cr.in0, '; BNE LR12 CR0 pairs_' ~ tag) }}
    {% endif %}
    {% if tail %}
    {{ gather(false) }}
    {% if hi == slot * out0_d3 + in0_d3 + 1 %}
    ADD LR1 LR1 {{ cr.ingroup }} ; ADD LR3 LR3 {{ cr.ingroup }} ;;
    {% endif %}
    {% endif %}
skip_{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
batch:
    SET LR5 LR10 ; SET LR6 CR0 ; SET LR13 {{ cr.channels }} ;;
    {{ counter('LR7', in0_d1 % 128) }}
    {{ counter('LR11', in0_d1 // 128) }}
    ADD LR11 LR11 LR10 ;;
channel:
    SET LR1 LR5 ; SET LR3 LR11 ; SET LR9 CR0 ;;
height_group:
    {% for chunk in range(outchunks) %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% for slot in range(9) %}
    {% set lo = [chunk * 128, slot * out0_d3 + 1] | max %}
    {% set hi = [(chunk + 1) * 128, slot * out0_d3 + in0_d3 + 1] | min %}
    {% if lo < hi %}
    {{ span(chunk, slot, lo, hi) }}
    {% endif %}
    {% endfor %}
    {{ row() }}
    {% endfor %}
    INC LR9 9 ;;
    BLT.S LR9 LR14 height_group ;;
    BEQ LR9 LR14 height_group ;;
    INC.MODP2 LR6 CR1 7 ; INC.MODP2 LR7 CR1 7 ;;
    BNE LR6 CR0 even_carry_done ;;
    INC LR5 1 ;;
even_carry_done:
    BNE LR7 CR0 odd_carry_done ;;
    INC LR11 1 ;;
odd_carry_done:
    DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR10 LR10 {{ cr.batchstride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
