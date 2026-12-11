{% macro add_row(mask, prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 %}
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row('CR15.L', true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add_row('CR15.L', false) }}
{% else %}
outer:
{% if (out0_d2 + 127) // 128 > 1 %}
    SET LR3 {{ cr.blocks }} ; DEC LR3 1 ;;
inner:
    {{ add_row('CR15.L', true) }}
    DEC LR3 1 ;;
    BLT.S CR0 LR3 inner ;;
{% endif %}
    {{ add_row(cr.tail ~ '.L', true) }}
    BLT.S LR1 {{ cr.rows }} outer ;;
{% endif %}
    HALT ;;
