    LD.LUT 0 {{ cr.lut_reciprocal }} LR1 ;;
    LD.LUT 1 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
    SET LR1 CR0 ; INC LR4 128 ;;
batch:
    SET LR1 CR0 ;;
feature:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.EE LR0 {{ cr.lift }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.active }}.L {{ cr.qf_precise }}.L {{ cr.residual }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.VE LR0 {{ cr.lift }} 0 LR0 {{ cr.active }}.L {{ cr.qf_precise }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_in0 }}.L {{ cr.delta }} LR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.delta }} LR4 ; SET LR3 CR0 ;;
{% macro product(prefetch, branch=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR5 LR2 ; INC LR2 1 {% if prefetch %}; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}{% if branch %}; INC LR3 1 ; BLT.S LR3 LR7 tile{% endif %} ;;
{% endmacro %}
{% if (in0_d1 + 127) // 128 <= 32 %}
{% for tile in range((in0_d1 + 127) // 128) %}
    {{ product(not loop.last) }}
{% endfor %}
{% else %}
    SET LR7 {{ cr.active }}.H ; DEC LR7 1 ;;
tile:
    {{ product(true, true) }}
    {{ product(false) }}
{% endif %}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_feature }}.L feature ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.last_feature }}.H batch ;;
    HALT ;;
