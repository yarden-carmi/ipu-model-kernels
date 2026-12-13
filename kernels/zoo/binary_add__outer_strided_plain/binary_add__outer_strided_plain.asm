{% macro add(mask, prefetch=false, looping=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if looping %} ; INC LR6 1 ; BLT.S LR6 {{ cr.loop_limit }} row{% endif %} ;;
{% endmacro %}
{% if out0_d1 <= 128 %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 > 1 %}
single_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} single_loop ;;
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    HALT ;;
{% elif out0_d1 % 128 == 0 %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * (out0_d1 // 128) > 1 %}
flat_loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} flat_loop ;;
{% endif %}
    {{ add('CR15.L') }}
    HALT ;;
{% else %}
    SET LR1 CR0 ;;
batch:
    SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if 1 < (out0_d1 + 127) // 128 <= 32 %}
{% for i in range((out0_d1 + 127) // 128 - 1) %}
    {{ add('CR15.L', true) }}
{% endfor %}
{% elif out0_d1 > 128 %}
row:
    {{ add('CR15.L', true, true) }}
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    DEC LR12 1 ; BGT.S LR12 CR1 batch ;;
    HALT ;;
{% endif %}
