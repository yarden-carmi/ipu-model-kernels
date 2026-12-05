    INC LR4 1 ; INC LR5 2 ; INC LR6 3 ;;
    LD.LUT 0 CR10 LR0 ; INC LR7 4 ;;
    LD.LUT 1 CR10 LR4 ;;
    LD.LUT 2 CR10 LR5 ;;
    LD.LUT 3 CR10 LR6 ;;
    LD.LUT 4 CR10 LR7 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR5 ;;
    LD.LUT 0 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 1 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 2 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 3 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 4 CR10 LR13 ;;
    MULT.EE LR0 {{ cr.scale32 }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR5 {{ cr.s0 }} ; INC LR8 128 ;;
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale32 }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR8 {{ cr.negbound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR8 {{ cr.negbound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full) }}
{% endfor %}
{% else %}
    SET LR12 {{ cr.tail }}.H ;;
{% if out0_d1 % 128 %}
    INC LR11 {{ chunks }} ;;
{% endif %}
next_row:
{% if out0_d1 % 128 %}
    INC LR2 1 ;;
    BEQ LR2 LR11 tail_row ;;
{% endif %}
    {{ row(cr.full) }}
{% if out0_d1 % 128 %}
    B next_row ;;
tail_row:
    {{ row(cr.tail) }}
    SET LR2 CR0 ;;
{% endif %}
    BLT.S LR1 LR12 next_row ;;
{% endif %}
    HALT ;;
