{% set chunks = (out0_d2 + 127) // 128 %}
{% set repeat = out0_d0 * out0_d1 > 1 %}
{% macro multiply_row(scalar, mask, last) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; SET LR4 LR1 ; INC LR1 1
    ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
    {%- if not last %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
    {%- elif repeat %} ; BLT.S LR1 {{ cr.rows }} plane
    {%- else %} ; HALT{% endif %} ;;
{% endmacro %}

# Evaluate the two divisors once, in the numerator's multiplier format.
{% for segment in range(5) %}
    LD.LUT {{ segment }} {{ cr.lut_reciprocal }} LR2
    {%- if segment %} ; INC LR2 1{% endif %}
    {%- if loop.last %} ; INC LR3 1{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.pair }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0
    {%- if not repeat %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;

{% if repeat %}
plane:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{% for scalar in ['LR0', 'LR3'] %}
{% for chunk in range(chunks) %}
    {{ multiply_row(scalar, cr.tail if loop.last else cr.full, loop.last and scalar == 'LR3') }}
{% endfor %}
{% endfor %}
{% if repeat %}
    HALT ;;
{% endif %}
