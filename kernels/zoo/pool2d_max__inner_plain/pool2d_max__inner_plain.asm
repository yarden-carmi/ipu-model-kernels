{% set tiles = (in0_d3 + 127) // 128 %}
{% set pack = [1, 128 // out0_d2] | max %}
{% set groups = out0_d3 // pack %}
{% set rem = out0_d3 % pack %}
{% macro columns(n, suffix) %}
{% for p in range(n) %}
    SET LR1 LR12 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if p %}INC LR6 {{ p * out0_d2 }} ;;{% endif %}
    DEC LR6 1 ; DEC LR1 {{ tiles }} ;;
col_{{ suffix }}_{{ p }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 {{ tiles }} ; SET LR10 LR9 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 {{ tiles }} ; INC LR10 127 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ; DEC LR10 127 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR10 1 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR10 127 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR10 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.outheight }} col_{{ suffix }}_{{ p }} ;;
    INC LR9 2 ;;
    BLT.S LR9 {{ cr.lane128 }} next_{{ suffix }}_{{ p }} ;;
    SET LR9 CR0 ; INC LR12 1 ;;
next_{{ suffix }}_{{ p }}:
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
    DEC LR3 1 ; SET LR14 CR0 ;;
channel:
    SET LR12 LR14 ; SET LR9 CR0 ; SET LR15 CR0 ;;
{% if groups %}
group:
    {{ columns(pack, 'full') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.groups }} group ;;
{% endif %}
{% if rem %}
    {{ columns(rem, 'tail') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endif %}
    ADD LR14 LR14 {{ cr.channelstep }} ; INC LR13 1 ; BLT.S LR13 {{ cr.totalchannels }} channel ;;
    HALT ;;
