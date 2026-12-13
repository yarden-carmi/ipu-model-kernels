{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d0 * out0_d1 * out0_d2 * ((out0_d3 + 127) // 128) <= 32 and out0_d3 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for i in range(out0_d0 * out0_d1 * out0_d2) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if not loop.last %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
    SET LR1 CR0 ;;
outer:
{% if (out0_d3 + 127) // 128 <= 32 %}
{% for i in range((out0_d3 + 127) // 128 - 1) %}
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
{% endif %}
