{% macro row(ds, next=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if next %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR7 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR7 ;;
    INC LR7 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.mask }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.mask }}.H {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR6 128 ; SET LR2 {{ cr.minus_one }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if rows > 1 %}
loop:
    {% if out0_d2 % 128 == 0 %}
    {{ row(cr.mask ~ '.H', true) }}
    {% else %}
    {{ row(cr.mask ~ '.L', true) }}
    {% endif %}
{% endif %}
    {% if out0_d2 % 128 == 0 %}{{ row(cr.mask ~ '.H') }}{% else %}{{ row(cr.mask ~ '.L') }}{% endif %}
    HALT ;;
