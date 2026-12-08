{% set stride = (out0_d2 + 127) // 128 %}
{% macro product(mask, next_label=none) %}
    {# Clip the signed zero-divisor correction before rescaling to finite saturation. #}
    MULT.RC.VE LR0 {{ cr.num_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ; INC LR2 {{ stride }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.recip }} LR14 ;;
    MULT.RC.VV LR14 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.recip }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    MULT.RC.VV LR14 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.recip }} LR14 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR7 ;;
    MULT.RC.VE LR14 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.recip }} LR15 ;;
    MULT.RC.VE LR15 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if next_label is not none %}
    ACC.ADD ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 {{ stride }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR3 LR5 {{ next_label }} ;;
{% else %}
    ACC.ADD ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
{%- endmacro %}

    INC LR7 1 ; INC LR8 2 ; INC LR9 3 ;;
    INC LR10 4 ; INC LR14 128 ;;
    ADD LR15 LR14 LR14 ;;
    MULT.VE LR0 CR0 0 LR7 {{ cr.full }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.mask_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% for i in range(stride) %}
{% set mask = cr.tail if i == stride - 1 else cr.full %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR2 LR1 ; SET LR3 LR1 ; ADD LR5 LR1 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR2 {{ stride }} ;;
    ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    {# Derive the signed zero-divisor mask once for the whole column chunk. #}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX.FIRST ;;
    MULT.VE LR0 {{ cr.neg_one }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in1 }}.L {{ cr.recip }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; LD.MULT R1 LR8 {{ cr.recip }} ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACC.SUB ; ACTIVATE.QUANTIZE relu {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR9 ;;
    ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    LD.MULT R1 LR9 {{ cr.recip }} ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR9 ;;
    LD.MULT.CYCLIC LR7 {{ cr.recip }} LR14 ;;
    LD.MULT R1 LR9 {{ cr.recip }} ;;
    MULT.RC.VV LR14 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR9 ;;
    LD.MULT R1 LR9 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if out0_d1 > 1 %}
chunk_{{ i }}:
    {{ product(mask, 'chunk_' ~ i) }}
{% endif %}
    {{ product(mask) }}
    INC LR1 1 ;;
{% endfor %}
    HALT ;;
