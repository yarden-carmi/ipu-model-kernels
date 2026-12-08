{# LR1 streams input rows; LR2/LR3 stream the two output row blocks. #}
{% set chunks = (out0_d2 + 127) // 128 %}
{% macro mul_row(scalar, dst, ds, next, halt, branch) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ dst }} ; INC {{ dst }} 1 {% if next %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} {% if branch %}; INC LR5 1 ; BLT.S LR5 {{ cr.more_channels }} {{ branch }}{% endif %} {% if halt %}; HALT{% endif %} ;;
{% endmacro %}
{% macro channel(prefetch, halt, branch='') %}
{% for f in range(2) %}
{% for i in range(chunks) %}
    {% set last = f == 1 and loop.last %}
    {{ mul_row('LR0' if f == 0 else 'LR4', 'LR2' if f == 0 else 'LR3', cr.tail if loop.last else cr.full, not last or prefetch, last and halt, branch if last else '') }}
{% endfor %}
{% endfor %}
{% endmacro %}
    DEC LR15 1 ; DEC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR15 ; INC LR15 1 {% if loop.first %}; ADD LR3 LR2 {{ cr.plane }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.pair }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% for n in range(out0_d0) %}
{% set last_batch = loop.last %}
{% if out0_d1 > 1 %}
channel_{{ n }}:
    {{ channel(true, false, 'channel_' ~ n) }}
{% endif %}
    {{ channel(not last_batch, last_batch) }}
{% if not loop.last %}
    SET LR2 LR3 ; ADD LR3 LR3 {{ cr.plane }} ; SET LR5 CR0 ;;
{% endif %}
{% endfor %}
