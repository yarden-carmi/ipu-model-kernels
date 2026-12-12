{% set w = in0_d3 %}
{% set h = in0_d2 %}
{% macro element(y) %}
    ADD LR1 LR11 CR0 ; ADD LR5 LR12 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 {{ (y // 2) * ((2*w + 127)//128) + ((y % 2)*w)//128 }} ; INC LR5 {{ ((y % 2)*w)%128 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
channel:
    SET LR10 CR0 ; SET LR11 LR8 ; SET LR12 CR0 ;;
    SET LR14 LR9 ;;
column:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for g in range((h + 31)//32) %}
{% for j in range([32,h-g*32]|min) %}
    {{ element(g*32+j) }}
{% endfor %}
{% endfor %}
    LD.MULT R1 LR14 {{ cr.operand }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR10 1 ; INC LR12 1 ;;
    ADD LR14 LR14 {{ cr.channels }} ;;
    BLT.S LR10 {{ cr.width_limit }} column ;;
    ADD LR8 LR8 {{ cr.channel_rows }} ; INC LR9 1 ; BLT.S LR9 {{ cr.channel_limit }} channel ;;
    HALT ;;
