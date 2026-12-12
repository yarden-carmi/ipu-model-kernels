{% macro load_input() -%}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1
{%- endmacro %}
{% macro row(ds, next=true, branch='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR6 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.clipped }} LR0 {% if next %}; {{ load_input() }}{% endif %} ;;
    LD.MULT.CYCLIC LR0 {{ cr.clipped }} LR10 ;;
    MULT.RC.VE LR10 {{ cr.neg_one }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {{ branch }} ;;
{% endmacro %}
{% set blocks = (out0_d1 + 127) // 128 %}
{% set unroll = out0_d0 == 1 and blocks <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1
    {%- if i == 0 %} ; DEC LR1 1 ; SET LR2 CR0
    {%- elif i == 1 %} ; DEC LR2 1 ; SET LR6 CR0
    {%- elif i == 2 %} ; INC LR6 128 ; SET LR10 CR0
    {%- elif i == 3 %} ; INC LR10 128
    {%- endif %} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    # Generate the saturation bound's power-of-two seed without a constant row.
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.clipped }} LR0 {% if unroll %}; {{ load_input() }}{% endif %} ;;
    # Doubling the denominator takes the NX8 zero-row sentinel out of the
    # subnormal range. The row macro restores the factor of two on store.
    MULT.EE LR0 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR0 {{ cr.clipped }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SET LR5 CR0 ;;
{% if unroll %}
    {% for i in range(blocks) %}
        {{ row(cr.tail if loop.last else cr.full, not loop.last) }}
    {% endfor %}
{% else %}
rows:
    SET LR4 CR0 ; {{ load_input() }} ;;
    {% if blocks > 1 %}
blocks:
    {{ row(cr.full, true, '; INC LR4 1 ; BLT.S LR4 LR7 blocks') }}
    {% endif %}
    {{ row(cr.tail, false, '; INC LR5 1 ; BLT.S LR5 LR8 rows') }}
{% endif %}
    HALT ;;
