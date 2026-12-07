{# Each column has a scalar reciprocal shared by all its numerator rows.
   Doubling the denominator normalizes the smallest NX8 magnitude before
   the LUT. Double the product in the accumulator before its final store. #}
{% macro row(ds, prefetch, extra='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 ; INC LR1 1{% if prefetch %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} {{ extra }} ;;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for segment in range(5) %}
    LD.LUT {{ segment }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
    SET LR6 CR0 ;;
batch:
    SET LR2 CR0 ;;
column:
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR5 CR0 ;;
    MULT.EE LR0 {{ cr.two }} 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% set full_rows = out0_d1 // 128 %}
{% if full_rows <= 32 %}
{% for chunk in range(full_rows) %}
    {{ row(cr.full, not loop.last or out0_d1 % 128 != 0) }}
{% endfor %}
{% else %}
full_row:
    {{ row(cr.full, true, '; INC LR5 1 ; BLT.S LR5 LR8 full_row') }}
    {{ row(cr.full, out0_d1 % 128 != 0) }}
{% endif %}
{% if out0_d1 % 128 %}
    {{ row(cr.tail, false) }}
{% endif %}
    INC LR2 1 ; BLT.S LR2 {{ cr.last_column }} column ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.last_batch }} batch ;;
    HALT ;;
