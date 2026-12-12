// Preserve mixed-range values by clamping positive and negative branches separately.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; DEC LR3 1 ;;
    INC LR13 128 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ;;
row:
{% if in0_d1 <= 3 and hi == 1 and lo == -1 %}
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR13 {{ cr.lower }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ; BLT.S LR2 LR15 row ;;
{% else %}
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR13 {{ cr.lower }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ; BLT.S LR2 LR15 row ;;
{% endif %}
    HALT ;;
