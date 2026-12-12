{% macro first(mask) -%}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }}
{%- endmacro %}
{% macro second(mask) -%}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
{% set groups = (out0_d1 + (128 // out0_d2) - 1) // (128 // out0_d2) %}
    LD.MULT R0 LR1 {{ cr.in0 }} {% if groups > 1 %}; SET LR2 {{ cr.first_limit }}{% endif %} ;;
stripe:
{% if groups > 1 %}
    # LR2 tracks the last full group before the stripe's tail.
    {{ first(cr.active) }} ;;
    {{ second(cr.active) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR2 stripe ;;
{% endif %}
    {{ first(cr.tail) }} ; BEQ LR1 {{ cr.last }} final ;;
    {{ second(cr.tail) }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if groups > 1 %}; ADD LR2 LR2 {{ cr.groups }}{% endif %} ; BEQ LR0 CR0 stripe ;;
final:
    {{ second(cr.tail) }} ; HALT ;;
