{% if out0_d2 % 128 == 64 and out0_d2 // 128 <= 32 and out0_d1 % 128 == 0 %}
{% macro full_row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR10 ; INC LR10 1 ; INC LR1 1 ;;
{% endmacro %}
{% macro shifted() %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR2 LR1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR6 ; INC LR2 1 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR6 ; SET LR1 LR2 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR10 ; INC LR10 1 ;;
{% endmacro %}
    SET LR6 {{ cr.lanes }} ; SET LR7 {{ cr.half }} ;;
pair:
{% for i in range(out0_d2 // 128) %}
    {{ full_row() }}
{% endfor %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR2 LR1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR6 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR6 ; SET LR1 LR2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR10 ; INC LR10 1 ;;
{% for i in range(out0_d2 // 128) %}
    {{ shifted() }}
{% endfor %}
    INC LR1 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.pair_limit }} pair ;;
    HALT ;;
{% else %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
item:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; INC LR8 1 ;;
    INC LR2 1 ; INC LR3 1 ; INC LR9 1 ;;
    BLT.S LR2 CR15 lane_ok ;;
    SET LR2 CR0 ; INC LR1 1 ;;
lane_ok:
    BLT.S LR9 {{ cr.width }} width_ok ;;
    SET LR9 CR0 ; SET LR2 CR0 ; INC LR1 1 ;;
{% if out0_d2 % 128 == 0 %}
    DEC LR1 1 ;;
{% endif %}
width_ok:
    BLT.S LR8 {{ cr.total }} not_end ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; HALT ;;
not_end:
    BLT.S LR3 CR15 item ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR4 LR10 ; SET LR3 CR0 ; INC LR10 1 ; BEQ LR0 CR0 item ;;
{% endif %}
