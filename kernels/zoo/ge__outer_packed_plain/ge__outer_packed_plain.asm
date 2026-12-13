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

{# A packed pair occupies CR12 rows. Slot zero is row aligned; slot one
   starts at the row/lane offset encoded in CR15. #}
{% set ds = cr.full ~ ('.H' if outgroups == 1 else '.L') %}
{% macro border(tag, line=false) %}
    {% if line %}SET LR5 {{ cr.width }} ;;
    INC LR5 2 ;;
border_pixel_{{tag}}:
    {% endif %}
    SET LR6 LR10 ;;
border_group_{{tag}}:
    {{ row(ds, true) }}
    DEC LR6 1 ; BLT.S CR1 LR6 border_group_{{tag}} ;;
    {% if line %}DEC LR5 1 ; BLT.S CR1 LR5 border_pixel_{{tag}} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
batch:
    SET LR9 LR3 ; SET LR7 {{ cr.height }}.L ;;
    {{ border('top', true) }}
height_loop:
    {{ border('left') }}
    SET LR5 {{ cr.width }} ;;
pair:
    SET LR1 LR9 ; SET LR6 LR10 ;;
first_slot:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    {{ row(ds) }}
    DEC LR6 1 ; BLT.S CR1 LR6 first_slot ;;
    DEC LR5 1 ; ADD LR1 LR9 {{ cr.slot }}.L ; SET LR6 LR10 ; BEQ LR5 CR1 end_pair ;;
second_slot:
    {% if in0_d1 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% elif in0_d1 % 16 <= 3 or in0_d1 % 16 >= 13 %}
    SET LR13 {{ cr.slot }}.H ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    SET LR12 LR1 {% if in0_d1 % 128 <= 64 %}; BEQ LR6 CR1 slot_loaded{% endif %} ;;
    INC LR12 1 ;;
slot_loaded:
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR11 ;;
    MULT.RC.VE LR13 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% else %}
    {# Some board tiles cut the channel dimension at an offset the cyclic
       window cannot address. Gather only valid lanes, crossing rows in place. #}
    SET LR13 {{ cr.slot }}.H ; SET LR12 LR1 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
gather:
    MULT.EE LR13 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR4 {{ cr.full }}.L ;;
    INC LR4 1 ; INC LR13 1 ;;
    BEQ LR4 LR11 gathered ;;
    BLT.S CR1 LR6 gather_more ;;
    BEQ LR4 {{ cr.height }}.H gathered ;;
gather_more:
    BLT.S LR13 LR11 gather ;;
    INC LR12 1 ; SET LR13 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ; B gather ;;
gathered:
    {% endif %}
    {{ row(ds) }}
    INC LR1 1 ; DEC LR6 1 ; BLT.S CR1 LR6 second_slot ;;
    DEC LR5 1 ;;
end_pair:
    ADD LR9 LR9 {{ cr.groups }} ; BLT.S CR0 LR5 pair ;;
    {{ border('right') }}
    DEC LR7 1 ; BLT.S CR1 LR7 height_loop ;;
    {{ border('bottom', true) }}
    ADD LR3 LR3 LR14 ; BLT.S LR2 LR15 batch ;;
    HALT ;;
