{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{# Clamp both signs: clamp the negated product, then negate and clamp again.
   The upper clamp must precede quantization even when the product overflows. #}
{% macro product(ds, next='', control='') -%}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR5 {{ cr.neg_bound_factor }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.recip }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR5 {{ cr.neg_bound_factor }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {{ next }} {{ control }} ;;
{%- endmacro %}
{% set preload = ' ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 ' ~ cr.in0 ~ ' LR0' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    DEC LR2 1 ; DEC LR1 1 ; SET LR4 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR2 ; INC LR2 1{% if loop.first %} ; SET LR5 CR0 ; SET LR6 CR1{% elif i == 1 %} ; SET LR8 CR1{% endif %} ;;
{% endfor %}
{# Use positive padding to construct a positive unit. Doubling the divisor
   before the LUT avoids its subnormal correction; double the reciprocal back. #}
    MULT.EE LR8 CR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ; INC LR5 128 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    MULT.EE LR5 {{ cr.unit_factor }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ; LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.recip }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ product(cr.tail if i % chunks == chunks - 1 else cr.full, ' ; INC LR1 1' if loop.last else preload) }}
{% endfor %}
{% elif out0_d1 % 128 == 0 or chunks == 1 %}
stream:
    {{ product(cr.tail, preload, ' ; BLT.S LR4 ' ~ cr.last ~ ' stream') }}
    {{ product(cr.tail, ' ; INC LR1 1') }}
{% else %}
    SET LR7 CR0 ;;
    INC LR7 {{ chunks - 1 }} ;;
row:
    SET LR3 CR0 ;;
full_chunk:
    {{ product(cr.full, preload, ' ; INC LR3 1 ; BLT.S LR3 LR7 full_chunk') }}
    BLT.S LR4 {{ cr.last }} next_row ;;
    {{ product(cr.tail, ' ; INC LR1 1') }}
    HALT ;;
next_row:
    {{ product(cr.tail, preload, ' ; BEQ LR0 LR0 row') }}
{% endif %}
    HALT ;;
