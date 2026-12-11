{# Two scans, followed by a Newton inversion of exp(-y) for log(sum). #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
chunk:
    SET LR3 LR1 ; SET LR4 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR4 1 ;;
    ADD LR3 LR3 {{ cr.chunks }} ;;
{% if reduction > 1 %}
scan:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR4 1 ;;
    ADD LR3 LR3 {{ cr.chunks }} ; BLT.S LR4 {{ cr.reduction }} scan ;;
{% endif %}
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR0 ;;
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR5 CR1 ;;
exp_scan:
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.neg }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.loghalf }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR5 ;;
    INC LR4 1 ; INC LR5 1 ; ADD LR3 LR3 {{ cr.chunks }} ;;
    BLT.S LR4 {{ cr.reduction }} exp_scan ;;
    SET LR5 CR1 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.temp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR4 1 ; INC LR5 1 ;;
{% if reduction > 1 %}
sum_scan:
    LD.MULT.CYCLIC LR5 {{ cr.temp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR4 {{ cr.reduction }} sum_scan ;;
{% endif %}
    SET LR6 LR5 ; SET LR7 LR5 ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR6 ;;
    SET LR5 CR1 ;;
    INC LR7 1 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.sixteen }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR8 LR7 ;;
    INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR8 ;;
    SET LR9 CR0 ;;
newton:
    LD.MULT R0 LR8 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.neglog }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR5 ;;
    LD.MULT.CYCLIC LR6 {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.temp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR8 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR7 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR8 ;;
    INC LR9 1 ;;
    BLT.S LR9 LR14 newton ;;
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if in0_d2 % 128 %}
    INC LR2 1 ;;
    BEQ LR2 {{ cr.chunks }} last ;;
{% else %}
    INC LR2 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR2 {{ cr.chunks }} chunk ;;
    HALT ;;
{% if in0_d2 % 128 %}
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% endif %}
