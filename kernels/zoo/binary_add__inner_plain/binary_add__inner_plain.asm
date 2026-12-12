{% if out0_d2 % 128 == 0 %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
{% if (out0_d2 + 127) // 128 <= 32 %}
{% macro streamed(mask, last) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if last %}; BLT.S LR1 {{ cr.penultimate }} stream_outer{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
stream_outer:
{% for i in range((out0_d2 + 127) // 128) %}
    {{ streamed(cr.tail ~ '.L' if loop.last else 'CR15.L', loop.last) }}
{% endfor %}
    HALT ;;
{% else %}
{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
outer:
    SET LR3 {{ cr.blocks }} ;;
loop:
    DEC LR3 1 ;;
    BEQ LR3 CR0 tail ;;
    {{ add_row('CR15.L') }}
    B loop ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
    BLT.S LR1 {{ cr.rows }} outer ;;
    HALT ;;
{% endif %}
{% endif %}
