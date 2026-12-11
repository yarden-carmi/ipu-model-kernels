{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    INC LR2 128 ; SET LR5 {{ cr.groups }} ;;
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 - 1) // 128) %}
    {{ add_row('CR15.L') }}
{% endfor %}
    {{ add_row(cr.tail ~ '.L') }}
{% else %}
    SET LR3 {{ cr.blocks }} ;;
loop:
    DEC LR3 1 ; BEQ LR3 CR1 tail ;;
    {{ add_row('CR15.L') }}
    B loop ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
{% endif %}
    DEC LR5 1 ; BNE LR5 CR1 outer ;;
    HALT ;;
