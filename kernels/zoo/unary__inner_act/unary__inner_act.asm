{% macro multiply(ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endmacro %}

{# Keep one reciprocal vector in R0 across the broadcast dimension.
   Double the divisor before the LUT to avoid its subnormal correction,
   then restore the reciprocal's scale once, not in the hot loop. #}
{% macro column(tag, ds) %}
    LD.MULT R0 LR4 {{ cr.in1 }} ; SUB LR2 LR1 {{ cr.chunks }} ; SET LR3 LR1 ; SET LR6 CR0 ;;
    MULT.VE LR0 {{ cr.twice }} 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.twice }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% if in0_d1 > 1 %}
rows_{{ tag }}:
    {{ multiply(ds) }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.row_last }} rows_{{ tag }} ;;
{% endif %}
    {{ multiply(ds) }} ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}

    SET LR7 CR0 ; SET LR8 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR7{% if i == 0 %} ; SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0{% else %} ; INC LR7 1{% endif %} ;;
{% endfor %}
{% if in0_d0 > 1 %}
batch:
{% endif %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
    {{ column('full_' ~ i, cr.full) }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
column:
    {{ column('full', cr.full) }}
    INC LR5 1 ; BLT.S LR5 LR14 column ;;
{% endif %}
    {{ column('tail', cr.tail) }}
{% if in0_d0 > 1 %}
    ADD LR1 LR3 CR1 ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_last }} batch ;;
{% endif %}
    HALT ;;
