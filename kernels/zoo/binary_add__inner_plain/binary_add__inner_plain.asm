{% if out0_d3 > 128 and out0_d3 % 128 != 0 and (out0_d3 + 127) // 128 <= 32 %}
{% macro row(mask, next=true, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; INC LR6 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if next %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %}; INC LR8 1 ; BLT.S LR8 {{ cr.plane_loop_limit }} fast_plane{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 {{ cr.minus_one }} ; SET LR8 CR0 ; INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
fast_plane:
{% for i in range((out0_d3 + 127) // 128) %}
    {{ row(cr.tail ~ '.L' if loop.last else 'CR15.L', true, loop.last) }}
{% endfor %}
{% endif %}
{% for i in range((out0_d3 + 127) // 128) %}
    {{ row(cr.tail ~ '.L' if loop.last else 'CR15.L', not loop.last) }}
{% endfor %}
    HALT ;;
{% elif out0_d3 > 128 and out0_d3 % 128 != 0 %}
{% macro item(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; INC LR2 128 ;;
plane:
    SET LR7 CR0 ;;
chunk:
    {{ item('CR15.L') }}
    INC LR7 1 ; BLT.S LR7 {{ cr.chunks_before_tail }} chunk ;;
    {{ item(cr.tail ~ '.L') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.planes }} plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 * ((out0_d3 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.penultimate_row }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% endif %}
