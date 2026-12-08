{# Keep one reciprocal vector in R0 while walking the numerator channels. #}
{% set stride = (out0_d2 + 127) // 128 %}
{% macro product(mask, prefetch) %}
    {# Clip the signed zero-divisor correction before rescaling it to a finite saturation value. #}
    MULT.RC.VE LR0 {{ cr.num_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.recip }} LR14 ;;
    MULT.RC.VV LR14 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.recip }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ;;
    MULT.RC.VV LR14 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR7 ;;
    LD.MULT.CYCLIC LR10 {{ cr.recip }} LR15 ;;
    MULT.RC.VE LR15 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.recip }} LR15 ;;
    MULT.RC.VE LR15 {{ cr.big }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACC.ADD ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% if prefetch %}
    INC LR2 {{ stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0
{% endif %}
{%- endmacro %}
{% macro chunk(mask, label) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR2 LR1 ; ADD LR5 LR1 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR5 {{ 2 * stride }} ;;
    ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ mask }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    {# Build a correction for true zero divisors, whose reciprocal cannot be stored as infinity. #}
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
{{ label }}:
    {{ product(mask, true) }} ; BLT.S LR2 LR5 {{ label }} ;;
{% endif %}
    {{ product(mask, false) }}
    INC LR1 1 ;;
{% endmacro %}

    INC LR7 1 ; INC LR8 2 ; INC LR9 3 ;;
    INC LR10 4 ; INC LR14 128 ;;
    ADD LR15 LR14 LR14 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR0 0 LR7 {{ cr.full }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.mask_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR8 ;;
    DEC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% if stride > 1 %}
{% for i in range(stride - 1) %}
    {{ chunk(cr.full, 'channel_' ~ i) }}
{% endfor %}
{% endif %}
    {{ chunk(cr.tail, 'channel_tail') }}
    HALT ;;
