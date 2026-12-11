{% macro add_row(mask, prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% if branch %} ; {{ branch }}{% endif %}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d2 % 128 == 0 %}
    {% if out0_d0 * out0_d1 * (out0_d2 // 128) > 1 %}
loop:
    {{ add_row(cr.full ~ '.L', true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' loop') }}
    {% endif %}
    {{ add_row(cr.full ~ '.L', false) }}
{% else %}
outer:
    {% if out0_d2 // 128 %}
    SET LR6 CR0 ;;
full_loop:
    {{ add_row(cr.full ~ '.L', true) }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.chunks }} full_loop ;;
    {% endif %}
    {{ add_row(cr.tail ~ '.L', false) }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} next_row ;;
    HALT ;;
next_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; B outer ;;
{% endif %}
    HALT ;;
