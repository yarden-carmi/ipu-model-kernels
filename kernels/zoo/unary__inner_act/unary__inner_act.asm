{% macro input_row(tag) %}
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{{ tag }}_pixel:
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; INC LR5 1 ;;
    INC LR3 1 ; BLT.S LR4 {{ cr.last_lane }} {{ tag }}_not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR4 LR14 ;;
{{ tag }}_not_full:
    BLT.S LR5 {{ cr.width }} {{ tag }}_more ;;
    INC LR1 1 ; BEQ CR0 CR0 {{ tag }}_done ;;
{{ tag }}_more:
    BLT.S LR3 {{ cr.lane_count }} {{ tag }}_pixel ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ CR0 CR0 {{ tag }}_pixel ;;
{{ tag }}_done:
{% endmacro %}
{% macro group(n, tag) %}
{% for i in range(n) %}{{ input_row(tag ~ '_' ~ i) }}{% endfor %}
{% if (n * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.group_tail if n == 4 else cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR4 LR14 ;;
{% endif %}
{% set zeros = (4 * in0_d3 + 127) // 128 - (n * in0_d3 + 127) // 128 %}
{% if zeros %}
    SET LR10 CR0 ;;
{{ tag }}_zero:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 LR13 {{ tag }}_zero ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR7 CR0 ; DEC LR2 1 ;;
    DEC LR4 1 ;;
    SET LR14 LR4 ;;
plane:
{% if in0_d2 // 4 %}
    SET LR6 CR0 ;;
group:
    {{ group(4, 'full') }}
    INC LR6 1 ; BLT.S LR6 LR11 group ;;
{% endif %}
{% if in0_d2 % 4 %}{{ group(in0_d2 % 4, 'odd') }}{% endif %}
    INC LR7 1 ; BLT.S LR7 LR12 plane ;;
    HALT ;;
