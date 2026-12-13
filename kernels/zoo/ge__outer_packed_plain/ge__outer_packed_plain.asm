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

{% macro column(tag, lane) %}
    {# Gather the selected channel into the height lanes; the two border lanes keep a zero gate. #}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR0 ; SET LR1 LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if in0_d2 > 1 %}
height_{{ tag }}:
    MULT.EE {{ lane }} {{ cr.gain }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR1 LR1 {{ cr.pitch }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BNE LR4 LR6 height_{{ tag }} ;;
    {% endif %}
    MULT.EE {{ lane }} {{ cr.gain }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ;;
    {{ row() }}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
    {{ counter('LR6', [in0_d2 - 2, 0] | max) }}
    {{ counter('LR14', ingroup) }}
batch:
    SET LR5 LR12 ; SET LR9 CR0 ; SET LR13 {{ cr.channels }} ;;
    {{ counter('LR10', in0_d1 % 128) }}
    {{ counter('LR11', in0_d1 // 128) }}
    ADD LR11 LR11 LR12 ;;
channel:
    {{ row(true) }}
    SET LR3 LR5 ;;
    {% if in0_d3 >= 2 %}
    {{ counter('LR7', in0_d3 // 2) }}
width_pair:
    {{ column('even', 'LR9') }}
    {# Rebase the same x pair to its second packed slot. #}
    SUB LR3 LR3 LR5 ; ADD LR3 LR3 LR11 ;;
    {{ column('odd', 'LR10') }}
    SUB LR3 LR3 LR11 ; ADD LR3 LR3 LR5 ;;
    ADD LR3 LR3 LR14 ; DEC LR7 1 ; BNE LR7 CR1 width_pair ;;
    {% endif %}
    {% if in0_d3 % 2 %}
    {{ column('tail', 'LR9') }}
    {% endif %}
    {{ row(true) }}
    INC.MODP2 LR9 CR1 7 ; INC.MODP2 LR10 CR1 7 ;;
    BNE LR9 CR0 even_carry_done ;;
    INC LR5 1 ;;
even_carry_done:
    BNE LR10 CR0 odd_carry_done ;;
    INC LR11 1 ;;
odd_carry_done:
    DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR12 LR12 {{ cr.batchstride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
