{% macro row(border=false) %}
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
    {% set tag = 'border' if border else 'inner' %}
    {% if out0_d1 % 128 %}
    {% if out0_d1 > 128 %}
    {% if border %}
    BLT.S LR11 LR5 full_{{tag}} ;;
    {% else %}
    BLT.S CR0 LR5 full_{{tag}} ;;
    {% endif %}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% if out0_d1 > 128 %}
    B stored_{{tag}} ;;
full_{{tag}}:
    {% endif %}
    {% endif %}
    {% if out0_d1 > 128 or not out0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% endif %}
stored_{{tag}}:
    INC LR2 1 ; INC LR8 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
batch:
    SET LR9 CR0 ; SET LR6 CR0 ;;
    DEC LR9 1 ;;
width_loop:
    SET LR7 CR0 ; SET LR3 LR10 ;;
    DEC LR7 1 ;;
height_loop:
    SET LR5 {{ cr.channels }} ; SET LR1 LR3 ;;
    BLT.S LR9 CR0 border ;;
    BEQ LR9 LR12 border ;;
    BLT.S LR7 CR0 border ;;
    BEQ LR7 {{ cr.height }} border ;;
group:
    SET LR4 CR0 ;;
gather:
    {# Fuse the signed comparison product into the channel-lane gather. #}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.one_tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_tail }}.L ; ADD LR1 LR1 {{ cr.plane }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 select_row ;;
    INC LR4 1 ; BLT.S LR4 LR11 gather ;;
select_row:
    {{ row() }}
    BLT.S CR0 LR5 group ;;
    ADD LR3 LR3 LR13 ; B next_height ;;
border:
    {{ row(true) }}
    DEC LR5 128 ;;
    BLT.S CR0 LR5 border ;;
next_height:
    INC LR7 1 ; BLT.S LR7 {{ cr.height }} height_loop ;;
    BLT.S LR9 CR0 next_width ;;
    BEQ LR9 LR12 next_batch ;;
    INC LR6 1 ; BLT.S LR6 LR11 next_width ;;
    SET LR6 CR0 ; INC LR10 1 ;;
next_width:
    INC LR9 1 ; B width_loop ;;
next_batch:
    ADD LR10 LR10 LR14 ; BLT.S LR2 LR15 batch ;;
    HALT ;;
