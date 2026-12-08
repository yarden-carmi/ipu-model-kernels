{% macro product(mask) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr[mask] }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14
{%- endmacro %}

{% set chunks = (out0_d2 + 127) // 128 %}
{% set rows = out0_d3 * chunks %}
{% set linear = out0_d0 == 1 and out0_d1 == 1 and rows <= 32 %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR8 {% if i %}; INC LR8 1{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar_ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 {% if linear %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;

{% if linear %}
{# When N=C=1 the two row orders coincide: stream across stripe boundaries. #}
{% for i in range(rows) %}
    {{ product('tail' if (i + 1) % chunks == 0 else 'active') }} ; SET LR14 LR1 {% if i and i % chunks == 0 %}; INC LR4 1{% endif %} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% else %}
# Input pointer LR1 walks N,C,W,chunks. Output LR5 walks chunks
# within a W plane, whose base advances by C*chunks for each W.
batch:
    SET LR3 CR0 ;;
channel:
    SET LR4 CR0 ; SET LR6 LR2 ;;
width:
    SET LR5 LR6 ; ADD LR15 LR1 {{ cr.full_chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if out0_d2 > 128 %}
full:
    {{ product('active') }} ; SET LR14 LR5 ; INC LR5 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 LR15 full ;;
{% endif %}
    {{ product('tail') }} ; SET LR14 LR5 ; INC LR1 1 ;;
    INC LR4 1 ; ADD LR6 LR6 {{ cr.width_stride }} ; BLT.S LR4 LR12 width ;;
    ADD LR2 LR2 LR13 ; INC LR3 1 ; BLT.S LR3 LR11 channel ;;
    ADD LR2 LR2 {{ cr.batch_skip }} ; INC LR9 1 ; BLT.S LR9 LR10 batch ;;
{% endif %}
    HALT ;;
