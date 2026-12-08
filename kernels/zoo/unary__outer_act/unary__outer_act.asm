{% macro row(ds, prefetch=false, branch=false) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR1 ; INC LR1 1 {% if prefetch %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} {% if branch %}; INC LR5 1 ; BLT.S LR5 LR8 full_loop{% endif %} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR4 CR0 ;;
{% for segment in range(5) %}
    LD.LUT {{ segment }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
    SET LR6 CR0 ;;
batch:
    SET LR2 CR0 ;;
column:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR0 {{ cr.two }} 0 LR0 {{ cr.scalar }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for chunk in range((out0_d2 + 127) // 128 - 1) %}
    {{ row(cr.full, true) }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
full_loop:
    {{ row(cr.full, true, true) }}
{% endif %}
    {{ row(cr.tail) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.last_column }} column ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.last_batch }} batch ;;
    HALT ;;
