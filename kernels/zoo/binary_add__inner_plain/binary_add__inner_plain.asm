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
{% macro add_row(mask, prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; DEC LR3 1 ; BGT LR3 CR0 {{ branch }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 > 1 %}
outer:
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128) %}
    {{ add_row(cr.tail ~ '.L' if loop.last else 'CR15.L', true) }}
{% endfor %}
    BLT.S LR1 {{ cr.outer_limit }} outer ;;
{% else %}
    SET LR3 {{ cr.blocks }} ; DEC LR3 2 ;;
loop:
    {{ add_row('CR15.L', true, 'loop') }}
    {{ add_row(cr.tail ~ '.L', true) }}
    BLT.S LR1 {{ cr.outer_limit }} outer ;;
{% endif %}
{% endif %}
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128) %}
    {{ add_row(cr.tail ~ '.L' if loop.last else 'CR15.L', not loop.last) }}
{% endfor %}
{% else %}
    SET LR3 {{ cr.blocks }} ; DEC LR3 2 ;;
last_loop:
    {{ add_row('CR15.L', true, 'last_loop') }}
    {{ add_row(cr.tail ~ '.L', false) }}
{% endif %}
    HALT ;;
{% endif %}
