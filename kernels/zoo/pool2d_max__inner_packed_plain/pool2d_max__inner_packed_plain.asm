{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set group = (9 * in0_d3 + 127) // 128 %}
{% macro right(ptr, lane, tag) %}
    BLT.S LR14 LR12 right_{{tag}} ; INC LR15 1 ;;
    SET LR14 CR0 ; LD.MULT R0 LR15 {{ cr.in0 }} ;;
right_{{tag}}:
    MULT.EE LR14 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ;;
{% endmacro %}
{% macro advance(ptr, lane, tag) %}
    INC {{ lane }} {{ stride }} ;;
    BLT.S {{ lane }} LR12 nowrap_{{tag}} ;;
    DEC {{ lane }} 128 ; INC {{ ptr }} 1 ;;
nowrap_{{tag}}:
{% endmacro %}
{% macro row(j) %}
{% set y = j * stride %}
    SET LR5 LR0 ; SET LR6 LR0 ; SET LR9 CR0 ;;
    INC LR5 {{ (y // 9) * group + ((y % 9) * in0_d3) // 128 }} ; INC LR6 {{ ((y + 1) // 9) * group + (((y + 1) % 9) * in0_d3) // 128 }} ; SET LR10 CR0 ;;
    INC LR9 {{ ((y % 9) * in0_d3) % 128 }} ; INC LR10 {{ (((y + 1) % 9) * in0_d3) % 128 }} ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
pixel_{{j}}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX.FIRST LR4 {{ cr.one }}.L ; ADD LR14 LR9 CR1 ; SET LR15 LR5 ;;
    {{ right('LR5', 'LR9', 't' ~ j) }}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR10 CR1 0 LR7 {{ cr.one }}.L {{ q }} ; AGG.MAX LR4 {{ cr.one }}.L ; ADD LR14 LR10 CR1 ; SET LR15 LR6 ;;
    {{ right('LR6', 'LR10', 'b' ~ j) }}
    {{ advance('LR5', 'LR9', 't' ~ j) }}
    {{ advance('LR6', 'LR10', 'b' ~ j) }}
    INC LR3 1 ; INC LR4 1 ;;
    BGE.S LR3 {{ cr.width }} finish_row_{{j}} ;;
    BLT.S LR4 LR12 pixel_{{j}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR4 CR0 ; B pixel_{{j}} ;;
finish_row_{{j}}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR11 1 ;;
    ADD LR1 LR1 {{ cr.out_step }} ; BGE.S LR11 {{ cr.height }} channel_done ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;; INC LR12 128 ;;
batch:
    SET LR13 CR0 ;;
channel:
    SET LR0 LR8 ; ADD LR1 LR2 LR13 ; SET LR11 CR0 ;;
row_group:
{% for j in range(9) %}
    {{ row(j) }}
{% endfor %}
    ADD LR0 LR0 {{ cr.group_step }} ; B row_group ;;
channel_done:
    ADD LR8 LR8 {{ cr.plane }} ; INC LR13 {{ (out0_d3 + 127) // 128 }} ;;
    BLT.S LR13 {{ cr.channel_limit }} channel ;;
    SUB LR2 LR1 LR13 ;;
    INC LR2 {{ (out0_d3 + 127) // 128 }} ;;
    BLT.S LR8 {{ cr.input_limit }} batch ;;
    HALT ;;
