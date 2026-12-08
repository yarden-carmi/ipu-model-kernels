{# Keep the reciprocal in R0 while streaming the numerator through cyclic slot 0.
   Reciprocal sees twice the denominator so a 2^-127 input reaches it as a
   normal number. Add the product twice to undo that factor. #}
{% macro product(ds, label, prefetch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.chunks }} {% if prefetch %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.chunks }} ; INC LR5 1 ; BLT.S LR5 {{ cr.penultimate }} {{ label }}{% endif %} ;;
{% endmacro %}
{% macro column(ds, label) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.two }} 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SUB LR4 LR1 {{ cr.chunks }} ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 LR1 ;;
{% if out0_d0 * out0_d1 > 1 %}
{{ label }}:
    {{ product(ds, label, true) }}
{% endif %}
    {{ product(ds, label, false) }}
{% endmacro %}

    DEC LR2 1 ;;
{% for segment in range(5) %}
    LD.LUT {{ segment }} {{ cr.lut_reciprocal }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% if out0_d2 >= 128 %}
chunk:
    {{ column(cr.full, 'full_rows') }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_chunk }} chunk ;;
{% endif %}
{% if out0_d2 % 128 != 0 %}
    {{ column(cr.tail, 'tail_rows') }}
{% endif %}
    HALT ;;
