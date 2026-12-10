{# Transpose the packed channel lanes into spatial output lanes. #}
{% macro chunk(n, tag) %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ;;
{% if n // pack %}
group_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR4 LR3 ;;
{% for s in range(pack) %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 {% if s > 0 %}; INC LR4 {{ in0_d1 }}{% endif %}{% if loop.last %} ; INC LR7 1 ; BLT.S LR7 {{ cr.group_end if n == 128 else cr.remainder_end }} group_{{ tag }}{% endif %} ;;
{% endfor %}
{% endif %}
{% if n % pack %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR4 LR3 ;;
{% for s in range(n % pack) %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 {% if s > 0 %}; INC LR4 {{ in0_d1 }}{% endif %} ;;
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full if n == 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    DEC LR2 1 ;;
channel:
    SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR1 1 ;;
row:
{% if in0_d3 // 128 %}
    SET LR8 CR0 ;;
chunk_loop:
    {{ chunk(128, 'full') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.chunk_end }} chunk_loop ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ chunk(in0_d3 % 128, 'tail') }}
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.plane_end }} row ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.channel_end }} channel ;;
    HALT ;;
