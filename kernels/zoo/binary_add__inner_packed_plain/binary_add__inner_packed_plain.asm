{% set w = out0_d3 %}
{% set n = [out0_d2, 128 // w] | min %}
{% set p = (n if out0_d2 % n == 0 else 1) - (1 if w == 32 and out0_d2 % 4 == 0 else 0) %}
{% set g = (9 * w + 127) // 128 %}

{# Scalar indexed reads cover offsets outside the cyclic window's alignment. #}
{% macro lanes(y, phase, limit) %}
lane_{{ y }}_{{ phase }}:
    MULT.EE LR10 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; INC LR12 1 ; INC LR10 1 ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; INC LR11 1 ; AGG.SUM LR12 {{ cr.one }}.L ; BLT.S LR12 {{ limit }} lane_{{ y }}_{{ phase }} ;;
{% endmacro %}

{% macro output_row(y, a, b, advance_a, advance_b) %}
{% set crossing = b + w > 128 %}
{% if (a + 3) % 16 <= 6 and (b + 3) % 16 <= 6 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR10 CR0 ; SET LR11 LR7 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR7 {% if a %}; INC LR10 {{ a }}{% endif %} {% if b %}; INC LR11 {{ b }}{% endif %} ;;
{% if crossing %}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR8 ;;
{% endif %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 {{ advance_a }} ; INC LR2 {{ advance_b - (1 if crossing else 0) }} ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR10 CR0 ; SET LR11 LR15 ; SET LR12 CR0 ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ; {% if a %}INC LR10 {{ a - 1 }}{% else %}DEC LR10 1{% endif %} ; INC LR11 {{ b }} ; DEC LR12 1 ;;
{% if crossing %}
    SET LR14 CR0 ;;
    INC LR14 {{ 127 - b }} ;;
    {{ lanes(y, 0, 'LR14') }}
    INC LR2 1 ; LD.MULT R1 LR2 {{ cr.in1 }} ; SET LR11 LR15 ;;
{% endif %}
    {{ lanes(y, 1, cr.last_lane) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 {{ advance_a }} ; INC LR2 {{ advance_b - (1 if crossing else 0) }} ;;
{% endif %}
{% if y + 1 < out0_d2 %}
    ADD LR4 LR4 {{ cr.out0_d1 }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 64 ;;
    ADD LR7 LR7 LR7 ;;
    ADD LR8 LR7 LR7 ; SET LR15 LR7 ;;
    DEC LR15 1 ;;
channel:
    SET LR4 LR3 ;;
{% for y in range(out0_d2) %}
{% set b = (y % 9) * w % 128 %}
{% set r = (y // 9) * g + ((y % 9) * w) // 128 %}
{% set rnext = ((y + 1) // 9) * g + (((y + 1) % 9) * w) // 128 if y + 1 < out0_d2 else ((out0_d2 + 8) // 9) * g %}
    {{ output_row(y, (y % p) * w, b, 1 if (y + 1) % p == 0 or y + 1 == out0_d2 else 0, rnext - r) }}
{% endfor %}
    INC LR3 1 ; INC LR5 1 ; INC LR6 1 ;;
    BGE.S LR5 {{ cr.channels }} finish ;;
    BLT.S LR6 {{ cr.out0_d1 }} channel ;;
    SET LR6 CR0 ; ADD LR3 LR3 {{ cr.batch_step }} ; BEQ LR0 CR0 channel ;;
finish:
    HALT ;;
