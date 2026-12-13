{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR1 CR0 ;;
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128 - 1) %}
    {{ add('CR15.L') }}
{% endfor %}
{% else %}
    SET LR3 {{ cr.blocks }} ;;
    DEC LR3 1 ;;
loop:
    {{ add('CR15.L') }}
    DEC LR3 1 ; BNE LR3 CR0 loop ;;
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
