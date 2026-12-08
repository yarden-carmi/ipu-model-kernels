{# LR1: first spatial input row, LR2: input cursor, LR3: channel.
   LR4: channel in R1, LR5: destination lane, LR6: output row,
   LR7: spatial group, LR0: zero. #}
{% macro pixel(last) %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; LD.MULT R1 LR2 {{ cr.in1 }} {% if last %}; SET LR8 LR4{% endif %} ;;
    MULT.EE {{ 'LR8' if last else 'LR4' }} CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.one }}.L {% if last %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR3 {{ cr.channel_limit }} channel{% else %}; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 {{ cr.minus_one }} ;;
    SET LR7 CR0 ;;
spatial:
    SET LR3 CR0 ; SET LR4 {{ cr.bank }} ;;
channel:
    SET LR2 LR1 ; SET LR5 {{ cr.minus_one }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for block in range((out0_d3 + 31) // 32) %}
{% for x in range(block * 32, [out0_d3, (block + 1) * 32] | min) %}
    {{ pixel(x == out0_d3 - 1) }}
{% endfor %}
{% endfor %}
    ADD LR1 LR1 {{ cr.width }} ; INC LR7 1 ; BLT.S LR7 {{ cr.plane_limit }} spatial ;;
    HALT ;;
