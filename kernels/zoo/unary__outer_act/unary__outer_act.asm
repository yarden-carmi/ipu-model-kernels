# The scratch round trips apply the reciprocal, scale the numerator before
# multiplication, and permit two-sided finite saturation with ACC.MAX.
# MULT cannot consume R_ACC directly; each of these conversions feeds MULT.
{% macro product(control='', finish='') %}
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.zero_bias }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR12 1 ; LD.MULT R0 LR12 {{ cr.recip }}{{ finish }} ;;
    MULT.EE LR0 {{ cr.baseline }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{{ control }} ;;
{% endmacro %}
{% macro packed_row(tag, columns) %}
    INC LR3 1 ; SET LR4 CR0 ;;
{% for col in range(columns) %}
    SET LR5 CR0 ;;
{{ tag }}_y{{ col }}:
    LD.MULT R0 LR3 {{ cr.in1 }} ; SUB LR1 LR2 CR1 ;;
    MULT.EE LR4 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ;;
    MULT.EE LR4 {{ cr.bias_prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR12 {{ cr.recip }} ; ADD LR6 LR12 CR1 ; INC LR12 2 ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.negative_limit }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ; DEC LR12 2 ; LD.MULT R0 LR12 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; ADD LR6 LR1 CR1 ;;
{% for chunk in range(out0_d1 // 128) %}
    {{ product(' ; INC LR5 1 ; BLT.S LR5 LR15 ' ~ tag ~ '_y' ~ col if loop.last else ' ; INC LR6 1 ; LD.MULT.CYCLIC LR6 ' ~ cr.in0 ~ ' LR0', ' ; ADD LR2 LR2 LR10 ; INC LR4 1' if loop.last else '') }}
{% endfor %}
    SUB LR2 LR2 LR14 ;;
    INC LR2 {{ out0_d1 // 128 }} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR9 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR6 CR1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ; INC LR6 2 ;;
    DEC LR6 2 ;;
    LD.MULT R0 LR6 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
batch:
{% if out0_d3 >= 4 %}
    SET LR8 CR0 ;;
group:
    {{ packed_row('group', 4) }}
    INC LR8 1 ; BLT.S LR8 LR7 group ;;
{% endif %}
{% if out0_d3 % 4 %}
    {{ packed_row('tail', out0_d3 % 4) }}
{% endif %}
    SUB LR2 LR2 LR10 ;;
    ADD LR2 LR2 LR14 ; INC LR9 1 ; BLT.S LR9 LR13 batch ;;
    HALT ;;
