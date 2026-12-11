{% set qi = cr.qf_in0 ~ '.L' %}
{% set scalar = cr.full ~ '.L' %}
{% macro chunk(tag, n, ds) %}
    SET LR2 CR0 ; SET LR11 CR0 ;;
    {% if n > 1 %}INC LR11 {{ n - 1 }} ;;{% endif %}
pixel_{{ tag }}:
    MULT.RC.VE LR15 CR1 0 LR0 {{ scalar }} {{ qi }} ; AGG.SUM.FIRST LR2 {{ scalar }} ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ scalar }} {{ qi }} ; AGG.SUM LR2 {{ scalar }} ;;
    {% for ky in range(3) %}
    {% if ky == 0 %}
    BEQ LR5 CR0 skip_{{ tag }}_{{ ky }} ; SUB LR8 LR3 {{ cr.v10 }} ;;
    {% elif ky == 1 %}
    SET LR8 LR3 ;;
    {% else %}
    {% if (out0_d2 - 1) * stride + 1 >= in0_d2 %}
    BEQ LR5 {{ cr.v9 }} skip_{{ tag }}_{{ ky }} ; ADD LR8 LR3 {{ cr.v10 }} ;;
    {% else %}ADD LR8 LR3 {{ cr.v10 }} ;;{% endif %}
    {% endif %}
    {% for kx in range(3) %}
    {% set tap = ky * 3 + kx + 1 %}
    {% if kx == 0 %}
    BEQ LR4 CR0 omit_{{ tag }}_{{ tap }} ; SUB LR9 LR8 CR1 ;;
    {% elif kx == 1 %}
    SET LR9 LR8 ;;
    {% else %}
    {% if (out0_d3 - 1) * stride + 1 >= in0_d3 %}
    BEQ LR4 {{ cr.v11 }} omit_{{ tag }}_{{ tap }} ; ADD LR9 LR8 CR1 ;;
    {% else %}ADD LR9 LR8 CR1 ;;{% endif %}
    {% endif %}
    SET LR7 LR6 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    INC LR7 {{ 2 * tap }} ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ scalar }} {{ qi }} ; AGG.SUM LR2 {{ scalar }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ scalar }} {{ qi }} ; AGG.SUM LR2 {{ scalar }} ;;
omit_{{ tag }}_{{ tap }}:
    {% if loop.last %}NOP ;;{% endif %}
    {% endfor %}
skip_{{ tag }}_{{ ky }}:
    {% endfor %}
    INC LR4 1 ; INC LR3 {{ stride }} ; BLT.S LR4 {{ cr.v11 }} next_{{ tag }} ;;
    SET LR4 CR0 ; INC LR5 1 ;;
    {% set dy = stride * (in0_d3 - out0_d3) %}
    {% for step in range(0, dy, 255) %}INC LR3 {{ [255, dy - step] | min }} ;;{% endfor %}
next_{{ tag }}:
    BLT.S LR2 LR11 more_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B end_{{ tag }} ;;
more_{{ tag }}:
    INC LR2 1 ; B pixel_{{ tag }} ;;
end_{{ tag }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    ADD LR14 LR15 LR15 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR15 ;;
    ADD LR7 LR6 CR1 ; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR14 ;;
    {% set pitch = (3 * out0_d3 + 127) // 128 %}
    {% if out0_d2 >= 3 %}
group:
    {% for j in range(pitch) %}
    {% set n = [128, 3 * out0_d3 - 128 * j] | min %}
    {{ chunk('group_' ~ j, n, cr.full ~ '.H' if n == 128 else cr.tail ~ '.L') }}
    {% endfor %}
    BLT.S LR5 {{ cr.v12 }} group ;;
    {% endif %}
    {% if out0_d2 % 3 %}
    {% set left = out0_d2 % 3 * out0_d3 %}
    {% for j in range((left + 127) // 128) %}
    {% set n = [128, left - 128 * j] | min %}
    {{ chunk('last_' ~ j, n, cr.full ~ '.H' if n == 128 else cr.tail ~ '.H') }}
    {% endfor %}
    {% for j in range((left + 127) // 128, pitch) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
    {% endfor %}
    {% endif %}
    INC LR6 20 ; INC LR1 1 ; BLT.S LR1 {{ cr.v13 }} channel ;;
    HALT ;;
