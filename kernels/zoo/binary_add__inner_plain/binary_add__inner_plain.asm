{% macro add_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop ;;
{% endif %}
    {{ add_row('CR15') }}
{% else %}
row:
    SET LR2 CR0 ;;
{% if out0_d2 > 128 %}
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_row('CR15') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.full_chunks_last }} chunk ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_row(cr.tail) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.outer_last }} row ;;
{% endif %}
    HALT ;;
