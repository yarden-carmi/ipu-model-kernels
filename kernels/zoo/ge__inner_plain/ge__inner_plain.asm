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

{% macro border(tag) %}
    SET LR7 LR12 ;;
    {% if (out0_d2 * out0_d1) % 128 %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 border_tail_{{ tag }} ;;
    {% endif %}
border_{{ tag }}:
    {{ row(cr.full ~ '.L', true, '; DEC LR7 1 ; BNE LR7 CR1 border_' ~ tag) }}
    {% if (out0_d2 * out0_d1) % 128 %}
border_tail_{{ tag }}:
    {{ row(cr.one ~ '.H', true) }}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ;;
batch:
    {{ border('left') }}
    SET LR6 CR0 ; SET LR10 CR0 ;;
    {% for digit in ('%x' % in0_d3) %}
    {% if not loop.first %}
    {% for bit in range(4) %}
    ADD LR10 LR10 LR10 ;;
    {% endfor %}
    {% endif %}
    INC LR10 {{ digit | int(base=16) }} ;;
    {% endfor %}
width:
    SET LR11 LR3 ; SET LR7 CR0 ;;
    DEC LR11 {{ inchunks }} ;;
    {# A single packed group spans the full padded height. #}
    SET LR9 {{ cr.bottom }} ; SET LR4 CR0 ;;
    INC LR9 1 ; DEC LR4 1 ;;
slot:
    SET LR1 LR11 ; SET LR5 {{ cr.channels }} ;;
dispatch:
    BEQ LR7 CR0 zero_lane ;;
    BGE.S LR7 {{ cr.bottom }} zero_lane ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather:
    {# One source row per channel; place the comparison product directly in its packed lane. #}
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR1 LR1 LR14 ; DEC LR5 1 ; BEQ LR4 {{ cr.last }} full_row ;;
    BEQ LR5 CR0 slot_done ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; B gather ;;
zero_lane:
    MULT.EE LR0 CR0 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; DEC LR5 1 ; BEQ LR4 {{ cr.last }} full_row ;;
    BNE LR5 CR0 zero_lane ;;
    B slot_done ;;
full_row:
    {{ row(cr.full ~ '.L') }}
    SET LR4 CR0 ;;
    DEC LR4 1 ; BNE LR5 CR0 dispatch ;;
slot_done:
    INC LR7 1 ; INC LR11 {{ inchunks }} ; DEC LR9 1 ; BNE LR9 CR1 slot ;;
    BLT.S LR4 CR0 width_done ;;
    {{ row(cr.one ~ '.H') }}
width_done:
    INC.MODP2 LR6 CR1 7 ; DEC LR10 1 ;;
    BNE LR6 CR0 width_continue ;;
    INC LR3 1 ;;
width_continue:
    BNE LR10 CR0 width ;;
    {{ border('right') }}
    ADD LR3 LR3 LR15 ; DEC LR13 1 ; BNE LR13 CR1 batch ;;
    HALT ;;
