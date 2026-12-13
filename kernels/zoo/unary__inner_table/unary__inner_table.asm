{% macro lut_row(base, i) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1
{% endmacro %}
{% macro transform(ds) %}
{% if act_out0 == 'sqrt' %}
    {# The generic LUT cannot resolve subnormal inputs. Preserve the seed's
       scaled rsqrt/product path. The negative-domain output table passes
       the nonnegative product through without rounding tiny roots to zero. #}
{% for i in range(5) %}
    {{ lut_row(cr.lut_rsqrt, i) }} ;;
{% endfor %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR0 {{ cr.correction }} ;;
{% for i in range(8) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %}{% if i < 5 %} ; {{ lut_row(cr.lut, i) }}{% elif i == 6 %} ; SET LR13 CR0{% elif i == 7 %} ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %}{% if not loop.last %} ;;
{% endif %}
{% endfor %}
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR13 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if in0_d0 != 1 or in0_d1 > 128 %}
    SET LR5 CR0 ; SET LR6 CR1 ;;
{% endif %}
{% if act_out0 != 'sqrt' %}
{% for i in range(5) %}
    {{ lut_row(cr.lut, i) }} ;;
{% endfor %}
{% endif %}
{% if in0_d0 == 1 and in0_d1 <= 128 %}
    {{ transform(cr.tail) }} ; HALT ;;
{% else %}
row:
{% if in0_d1 > 128 %}
full_row:
    {{ transform(cr.full) }} ; INC LR2 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ cr.chunks }} full_row ;;
{% endif %}
    {{ transform(cr.tail) }} ; INC LR2 1 ; INC LR5 1 ; BEQ LR5 {{ cr.rows }} done ;;
    SET LR6 CR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ CR0 CR0 row ;;
done:
    HALT ;;
{% endif %}
