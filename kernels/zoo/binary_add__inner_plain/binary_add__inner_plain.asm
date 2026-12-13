{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.rows }} ;;
    DEC LR2 1 ;;
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128 - 1) %}
    {{ add('CR15.L') }}
{% endfor %}
{% else %}
    SET LR4 {{ cr.blocks }} ;;
    DEC LR4 1 ;;
loop:
    {{ add('CR15.L') }}
    DEC LR4 1 ;;
    BNE LR4 CR0 loop ;;
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    ADD LR2 LR2 {{ cr.gap }} ; DEC LR3 1 ;;
    BNE LR3 CR0 outer ;;
    HALT ;;
