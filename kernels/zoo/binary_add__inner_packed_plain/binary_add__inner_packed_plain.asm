{% macro chunk(slot, chunk, mask) %}
    SET LR3 LR1 ; SET LR5 CR0 ;;
    INC LR3 {{ (slot * in0_d3) // 128 + chunk }} ; INC LR5 {{ (slot * in0_d3) % 128 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% if (slot * in0_d3) % 128 + [128, in0_d3 - chunk * 128] | min > 128 %}
    INC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR6 ;;
    {% endif %}
    MULT.RC.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.operand }} ; SET LR4 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 1 ;;
{% endmacro %}
{% macro group(slots) %}
    {% for s in range(slots) %}
    {% for c in range((in0_d3 + 127) // 128) %}
    {{ chunk(s, c, cr.last_tail if c == (in0_d3 + 127) // 128 - 1 else 'CR15') }}
    {% endfor %}
    {% endfor %}
    INC LR1 {{ (in0_d3 * 4 + 127) // 128 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 128 ;;
plane:
    SET LR8 CR0 ;;
    {% if (in0_d2 + 3) // 4 > 1 %}
group_loop:
    {{ group(4) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.last_row }} group_loop ;;
    {% endif %}
    {{ group((in0_d2 - 1) % 4 + 1) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.planes }} plane ;;
    HALT ;;
