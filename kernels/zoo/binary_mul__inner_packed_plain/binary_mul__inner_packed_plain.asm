{% set pack = [1, 512 // in0_d3] | max %}
{% set gr = ((in0_d3 * pack + 511) // 512) * 4 %}
{% set groups = in0_d2 // pack %}
{% set rem = in0_d2 % pack %}
{% macro row(ds, loop_end=false) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if loop_end %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR1 1 ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
channel:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ;;
{% if groups > 0 %}
{% if groups > 32 %}
    SET LR4 CR0 ;;
group:
{% endif %}
{% for group_index in range(groups if groups <= 32 else 1) %}
{% for i in range(gr) %}
    {{ row(cr.full ~ '.L' if (i+1)*128 <= pack * in0_d3 else (cr.fulltail ~ '.L' if i*128 < pack*in0_d3 else cr.zero ~ '.L'), groups > 32 and loop.last) }}
{% endfor %}
{% endfor %}
{% endif %}
{% if rem %}
{% for i in range(gr) %}
    {{ row(cr.full ~ '.L' if (i+1)*128 <= rem*in0_d3 else (cr.tail ~ '.L' if i*128 < rem*in0_d3 else cr.zero ~ '.L')) }}
{% endfor %}
{% endif %}
    BLT.S LR1 {{ cr.channel_limit }} channel ;;
    HALT ;;
