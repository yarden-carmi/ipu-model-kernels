{# LR1 streams input rows; LR2/LR3 stream the two output row blocks. #}
{% set chunks = (out0_d2 + 127) // 128 %}
{% macro mul_row(scalar, dst, ds, next, halt) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ dst }} ; INC {{ dst }} 1 {% if not halt %}; INC LR1 1{% endif %} {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} {% if halt %}; HALT{% endif %} ;;
{% endmacro %}
    DEC LR15 1 ; DEC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR15 ; INC LR15 1 {% if loop.first %}; ADD LR3 LR2 {{ cr.plane }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.pair }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 {% if out0_d1 == 1 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% for n in range(out0_d0) %}
{% set last_batch = loop.last %}
{% if out0_d1 > 1 %}
    SET LR5 CR0 ;;
channel_{{ n }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{% for f in range(2) %}
{% for i in range(chunks) %}
    {% set end_channel = f == 1 and loop.last %}
    {{ mul_row('LR0' if f == 0 else 'LR4', 'LR2' if f == 0 else 'LR3', cr.tail if loop.last else cr.full, not end_channel or (out0_d1 == 1 and not last_batch), end_channel and out0_d1 == 1 and last_batch) }}
{% endfor %}
{% endfor %}
{% if out0_d1 > 1 %}
    INC LR5 1 ; BLT.S LR5 {{ cr.out0_d1 }} channel_{{ n }} ;;
{% endif %}
{% if not loop.last %}
    SET LR2 LR3 ; ADD LR3 LR3 {{ cr.plane }} ;;
{% endif %}
{% endfor %}
{% if out0_d1 > 1 %}
    HALT ;;
{% endif %}
