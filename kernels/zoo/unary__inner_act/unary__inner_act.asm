    INC LR4 1 ; INC LR5 2 ; INC LR6 3 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ; INC LR7 4 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR4 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR5 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR6 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR5 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR13 ;;
    INC LR13 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR13 ;;
    INC LR13 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR13 ;;
    INC LR13 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR13 ;;
    INC LR13 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR13 ;;
    MULT.EE LR0 {{ cr.scale32 }} 0 LR0 {{ cr.full }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} LR0 ;;
    LD.MULT R1 LR5 {{ cr.s0 }} ; INC LR8 128 ;;
    LD.MULT R0 LR0 {{ cr.s0 }} ;;
{% set chunks = (out0_d1 + 127) // 128 %}
    INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for i in range(out0_d0 * chunks) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.negative_scale32 }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR8 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.negative_one }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR8 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if i + 1 < out0_d0 * chunks %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
    INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
    HALT ;;
