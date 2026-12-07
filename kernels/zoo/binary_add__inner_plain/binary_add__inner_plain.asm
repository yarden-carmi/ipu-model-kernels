{% macro fast(mask, final=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.operand }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if not final %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ; INC LR3 1 ;;
{% endmacro %}
{% if 1 < (in0_d2 + 127) // 128 <= 32 and in0_d0 * in0_d1 > 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    SET LR3 CR0 ;;
    {% for i in range((in0_d2 + 127) // 128) %}
    {{ fast(cr.tail ~ '.L' if loop.last else 'CR15.L') }}
    {% endfor %}
    BLT.S LR5 {{ cr.limit }} fast_row ;;
    SET LR3 CR0 ;;
    {% for i in range((in0_d2 + 127) // 128) %}
    {{ fast(cr.tail ~ '.L' if loop.last else 'CR15.L', loop.last) }}
    {% endfor %}
    HALT ;;
{% else %}
{% macro compute(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.operand }} ; MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR2 128 ;;
row:
    SET LR3 CR0 ;;
chunk:
    {% if in0_d2 % 128 != 0 %}
    BEQ LR3 {{ cr.last }} last ;;
    {% endif %}
    {{ compute('CR15.L') }}
    {% if in0_d2 % 128 != 0 %}
    B chunk ;;
last:
    {{ compute(cr.tail ~ '.L') }}
    {% else %}
    BLT.S LR3 {{ cr.chunks }} chunk ;;
    {% endif %}
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
