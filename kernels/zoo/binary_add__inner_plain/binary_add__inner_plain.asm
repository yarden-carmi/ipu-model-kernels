{% macro add_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% if out0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop ;;
{% endif %}
    {{ add_row('CR15.L') }}
    HALT ;;
{% else %}
    SET LR2 CR0 ;;
row:
{% if out0_d2 % 128 != 0 and out0_d2 > 128 %}
    SET LR3 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ; BEQ LR3 CR0 last ;;
    {{ add_row('CR15.L') }}
    INC LR1 1 ; B chunk ;;
last:
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_row(cr.tail ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {% if out0_d2 % 128 != 0 and out0_d2 > 128 %}{{ cr.outer }}{% else %}{{ cr.rows }}{% endif %} row ;;
    HALT ;;
{% endif %}
