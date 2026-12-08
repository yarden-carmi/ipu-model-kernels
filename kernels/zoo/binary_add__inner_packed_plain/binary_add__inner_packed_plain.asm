{% macro sum_row(offset, ds=cr.tail ~ '.L') %}
    LD.MULT R1 LR3 {{ cr.operand }} ; MULT.RC.VE {{ offset }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR7 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
{% if pack == 2 %}
    SET LR8 CR0 ;;
    INC LR8 {{ in0_d3 }} ;;
plane:
    SET LR3 CR0 ; SET LR4 CR0 ;;
{% if in0_d2 >= 2 %}
pair:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    {{ sum_row('LR0') }}
    {{ sum_row('LR8') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.pairs }} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    {{ sum_row('LR0') }}
{% endif %}
    BLT.S LR2 {{ cr.rows }} plane ;;
{% else %}
plane:
    SET LR3 CR0 ;;
{% if in0_d3 > 128 and in0_d3 % 128 %}
    SET LR4 CR0 ;;
spatial:
    SET LR5 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    {{ sum_row('LR0', 'CR15.L') }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.full_chunks }} chunk ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    {{ sum_row('LR0') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.height }} spatial ;;
{% else %}
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    {{ sum_row('LR0') }}
    BLT.S LR3 {{ cr.plane_rows }} row ;;
{% endif %}
    BLT.S LR2 {{ cr.rows }} plane ;;
{% endif %}
    HALT ;;
