{# Prescale before reciprocal to avoid the LUT floor, then restore the
   scale once per denominator chunk. Keep that vector resident in R0
   and pipeline numerator loads; the final multiply needs no next load. #}
{% macro product(ds) %}
MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.stride }}
{%- endmacro %}
{% macro chunk(tag, ds) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR2 LR1 ; SET LR3 CR0 ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SUB LR4 LR2 {{ cr.stride }} ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if out0_d1 > 1 %}
row_{{ tag }}:
    {{ product(ds) }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.stride }} ; INC LR3 1 ; BLT.S LR3 {{ cr.rows_last }} row_{{ tag }} ;;
{% endif %}
    {{ product(ds) }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR1 ;;
    DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
{% endfor %}
    SET LR1 CR0 ;;
{% if out0_d2 >= 128 %}
full_chunk:
    {{ chunk('full', cr.full) }}
    INC LR1 1 ; BLT.S LR1 {{ cr.full_last }} full_chunk ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ chunk('tail', cr.tail) }}
{% endif %}
    HALT ;;
