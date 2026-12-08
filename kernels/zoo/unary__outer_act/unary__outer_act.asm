{# One denominator per row keeps zero and finite reciprocals from sharing a scale. #}
{% macro product(ds, prefetch, branch='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 {% if prefetch %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1{% endif %} {{ branch }} ;;
{% endmacro %}

{% macro column_body(label, next_column) %}
    {# Doubling brings a 2^-127 denominator into the normal range; add the product twice to compensate. #}
    MULT.EE LR0 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; SET LR5 CR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% set prefix = (out0_d1 - 1) // 128 %}
{% if prefix <= 32 %}
{% for group in range(prefix) %}
    {{ product(cr.full, true) }}
{% endfor %}
{% else %}
{{ label }}_group:
    {{ product(cr.full, true, '; INC LR5 1 ; BLT.S LR5 ' ~ cr.penultimate ~ ' ' ~ label ~ '_group') }}
{% endif %}
{% if next_column %}
    {{ product(cr.tail, false, '; LD.MULT R0 LR1 ' ~ cr.in1 ~ ' ; INC LR1 1 ; BLT.S LR1 LR7 ' ~ label) }}
{% else %}
    {{ product(cr.tail, false) }}
{% endif %}
{% endmacro %}

    DEC LR2 1 ; DEC LR3 1 ; DEC LR4 1 ;;
{% for segment in range(5) %}
    LD.LUT {{ segment }} {{ cr.lut_reciprocal }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% if out0_d0 == 1 %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if out0_d2 > 1 %}
column:
    {{ column_body('column', true) }}
{% endif %}
    {{ column_body('final_column', false) }}
{% else %}
column:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ column_body('column', false) }}
    INC LR6 1 ; BGE.S LR6 {{ cr.last_chunk }} done ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last_column }} column ;;
    SET LR1 CR0 ; B column ;;
done:
{% endif %}
    HALT ;;
