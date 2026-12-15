{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d1 % 2 == 0 and (2 * out0_d2) % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 // 128 > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% else %}
    SET LR8 CR0 ;;
outer:
    SET LR5 CR0 ;;
group:
    SET LR6 CR0 ;;
rows:
{% if out0_d1 % 2 %}
    SET LR7 {{ cr.group_limit }} ;;
    BEQ LR5 LR7 odd_group ;;
{% endif %}
    BEQ LR6 {{ cr.width_limit }} regular_tail ;;
    {{ row('CR15.L') }}
    INC LR6 1 ; BEQ LR0 CR0 rows ;;
regular_tail:
    {{ row(cr.tail ~ '.L') }}
    BEQ LR0 CR0 next_group ;;
{% if out0_d1 % 2 %}
odd_group:
    BLT.S LR6 {{ cr.odd_full }} odd_full_row ;;
{% if out0_d2 % 128 %}
    BEQ LR6 {{ cr.odd_full }} odd_tail_row ;;
{% endif %}
    {{ row('CR0.L') }}
    BEQ LR0 CR0 odd_next ;;
odd_full_row:
    {{ row('CR15.L') }}
    BEQ LR0 CR0 odd_next ;;
{% if out0_d2 % 128 %}
odd_tail_row:
    {{ row(cr.odd_tail ~ '.L') }}
{% endif %}
odd_next:
    INC LR6 1 ; BLT.S LR6 {{ cr.width_limit }} rows ;;
{% endif %}
next_group:
    INC LR5 1 ; BLT.S LR5 {{ cr.group_limit }} group ;;
    INC LR8 1 ; BLT.S LR8 {{ cr.outer_limit }} outer ;;
{% endif %}
    HALT ;;
