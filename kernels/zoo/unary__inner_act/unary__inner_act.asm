    INC LR4 1 ; INC LR5 2 ; INC LR6 3 ;;
    INC LR7 4 ; INC LR8 5 ; INC LR9 6 ;;
    LD.LUT 0 CR10 LR0 ;;
    LD.LUT 1 CR10 LR4 ;;
    LD.LUT 2 CR10 LR5 ;;
    LD.LUT 3 CR10 LR6 ;;
    LD.LUT 4 CR10 LR7 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.s0 }} ; INC LR3 128 ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.s0 }} ;;
    MULT.EE LR3 {{ cr.mask_fraction }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD10 7 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR7 ;;
    LD.MASK LR0 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MASK LR7 {{ cr.s0 }} ; INC LR15 6 ;;
    LD.MULT R0 LR4 {{ cr.s0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.H ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR5 ;;
    LD.MULT R1 LR5 {{ cr.s0 }} ;;
    BEQ {{ cr.qf_in1 }}.L LR14 unsigned_scalar ;;
    MULT.EE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR9 ;;
    B scalar_ready ;;
unsigned_scalar:
    INC LR15 1 ;;
    MULT.EE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR9 ;;
scalar_ready:
    LD.MULT R0 LR9 {{ cr.s0 }} ;;
    LD.MULT R1 LR8 {{ cr.s0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ;;
    MULT.EE LR0 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR9 ;;
    SET LR11 CR0 ; INC LR2 7 ; INC LR10 8 ;;
    INC LR11 9 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.s0 }} ;;
    MULT.EE LR0 {{ cr.neg_sign_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.s0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR11 ;;
    LD.MULT R0 LR4 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR4 ;;
    LD.LUT 0 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 1 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 2 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 3 CR10 LR13 ;;
    INC LR13 1 ; LD.LUT 4 CR10 LR13 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR10 ;;
    MULT.EE LR0 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR10 ;;
    SET LR2 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; INC LR13 11 ;;
    INC LR15 7 ;;
    LD.MULT R0 LR15 {{ cr.s0 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.s0 }} LR15 ;;
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.pos_sign_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR6 ;;
    MULT.RC.VE LR0 {{ cr.neg_sign_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.s0 }} LR7 ; LD.MULT R0 LR0 {{ cr.s0 }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.floor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.EE LR3 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.EE LR3 {{ cr.floor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.EE LR3 {{ cr.floor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR4 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 {{ cr.floor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.EE LR3 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.EE LR3 {{ cr.floor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.EE LR3 {{ cr.floor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR5 ; LD.MULT R0 LR9 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR13 ; LD.MULT R0 LR15 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR13 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.s0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.s0 }} LR3 ;;
    MULT.RC.VE LR3 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR10 {{ cr.s0 }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full) }}
{% endfor %}
{% else %}
    SET LR12 {{ cr.tail }}.H ;;
{% if out0_d1 % 128 %}
    INC LR11 {{ chunks }} ;;
{% endif %}
loop:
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
next_row:
{% endif %}
    BLT.S LR1 LR12 loop ;;
{% endif %}
    HALT ;;
