{# Transpose packed input into output lanes, then add the aligned second input. #}
{% macro group(count, mask) %}
{% for x in range(count) %}
{% for y in range(in0_d2) %}
    SET LR1 LR11 ; SET LR5 LR12 ; SET LR2 CR0 ;;
    INC LR1 {{ y // 2 }} ; INC LR5 {{ x + (y % 2) * in0_d3 }} ; INC LR2 {{ x * in0_d2 + y }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ;;
{% endfor %}
{% endfor %}
    LD.MULT R1 LR14 {{ cr.in1 }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR12 4 ;;
    INC LR14 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    SET LR14 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
channel:
    SET LR12 CR0 ; SET LR10 CR0 ;;
{% if in0_d3 // 4 > 0 %}
full_group:
    {{ group(4, cr.packed_tail ~ '.L') }}
    INC LR10 1 ; BLT.S LR10 {{ cr.groups }} full_group ;;
{% endif %}
{% if in0_d3 % 4 %}
    {{ group(in0_d3 % 4, cr.last_tail ~ '.L') }}
{% endif %}
    ADD LR11 LR11 {{ cr.channel_rows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.channel_limit }} channel ;;
    HALT ;;
