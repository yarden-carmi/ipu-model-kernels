{% set multiple = out0_d2 % 128 == 0 %}
{% set width = (out0_d2 + 127) // 128 %}
{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% if multiple %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if width * out0_d0 * out0_d1 > 1 %}
loop:
    {{ add_row('CR15.L', true) }}
{% endif %}
    {{ add_row('CR15.L', false) }}
    HALT ;;
{% else %}
    SET LR5 {{ cr.outer_rows }} ;;
outer_loop:
    SET LR6 {{ cr.widthm1 }} ;;
{% if width > 1 %}
full_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    DEC LR6 1 ; BNE LR6 CR0 full_loop ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    DEC LR5 1 ; BNE LR5 CR0 outer_loop ;;
    HALT ;;
{% endif %}
