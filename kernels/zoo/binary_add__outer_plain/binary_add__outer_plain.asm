{% macro process(last) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 LR1 ;{% if not last %} INC LR1 1 ;{% endif %} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_scalar }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ 'CR15.L' if out0_d2 % 128 == 0 else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 {% if last %}; HALT{% else %}; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 {{ cr.fast_limit }} loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR2 128 ; LD.MULT R1 LR0 {{ cr.scalar }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d3 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ process(false) }}
{% endif %}
    {{ process(true) }}
