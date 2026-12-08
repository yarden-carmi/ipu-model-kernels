{% if out0_d1 <= 128 %}
{% macro add_row(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.fast_limit }} loop{% else %}; HALT{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
{% else %}
{% macro chunk(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR6 {{ cr.positions }} ;;
outer:
    SET LR7 {{ cr.chunks }} ;;
    DEC LR7 1 ;;
inner:
    {{ chunk('CR15.L') }}
    DEC LR7 1 ;;
    BNE LR7 CR0 inner ;;
    {{ chunk(cr.tail ~ '.L') }}
    DEC LR6 1 ;;
    BNE LR6 CR0 outer ;;
    HALT ;;
{% endif %}
