{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
    INC LR4 1 ;;
{% endmacro %}
{% if in0_d3 < 128 and in0_d3 % 32 == 0 and in0_d2 % 4 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {% for i in range(4) %}
    SET LR{{ 6 + i }} CR0 ;;
    {% if (i * in0_d3) % 128 %}
    INC LR{{ 6 + i }} {{ (i * in0_d3) % 128 }} ;;
    {% endif %}
    {% endfor %}
group:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% for i in range(4) %}
    {% if i > 0 and (i * in0_d3) % 128 == 0 %}
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% endif %}
    MULT.RC.VE LR{{ 6 + i }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; SET LR3 LR4 ; INC LR4 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    {% endfor %}
    INC LR1 1 ; INC LR5 1 ; BLT.S LR5 LR13 group ;;
    HALT ;;
{% elif in0_d0 == 1 and (in0_d3 <= 128 or in0_d3 % 128 == 0) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ LR14 CR0 final ;;
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR4 LR1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 LR15 loop ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR5 CR0 ;;
n_loop:
    SET LR6 CR0 ; SET LR7 LR5 ;;
c_loop:
    SET LR4 LR7 ; SET LR8 CR0 ;;
h_loop:
{% if in0_d3 > 128 %}
    SET LR9 CR0 ;;
chunk_loop:
    {{ row('CR15.L') }}
    INC LR9 1 ; BLT.S LR9 {{ cr.last_chunk }} chunk_loop ;;
{% else %}
    {{ row(cr.last_tail ~ '.L') }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.last_h }} h_loop ;;
    ADD LR7 LR7 {{ cr.channel_stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.last_c }} c_loop ;;
    ADD LR5 LR5 {{ cr.plane }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last_n }} n_loop ;;
    HALT ;;
{% endif %}
