{% set chunks = (out0_d2 + 127) // 128 %}
{# Apply the same power-of-two gain to both inputs before division.
   This leaves finite quotients unchanged and lets near-zero divisor
   quotients reach the signed saturation clamps. #}
{% macro product(ds, ahead=false, col=0) %}
    MULT.RC.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scaled }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR5 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scaled }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST{% if ahead %} ; INC LR1 {{ chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    MULT.EE LR5 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 {{ chunks }}{% if ahead %} ; BLT.S LR1 LR4 rows_{{ col }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR13{% if i %} ; INC LR13 1{% endif %} ;;
{% endfor %}
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.limit }} LR0 ; INC LR5 128 ;;
    LD.MULT R1 LR0 {{ cr.limit }} ;;
{% for col in range(chunks) %}
{# Keep one reciprocal tile resident across all broadcast rows. #}
{% set ds = cr.tail if loop.last else cr.full %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR1 LR3 ; SET LR2 LR3 ; SET LR4 {{ lr.end }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.inverse }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% if col %} ; INC LR4 {{ col }}{% endif %} ; DEC LR2 {{ chunks }} ;;
    LD.MULT R0 LR0 {{ cr.inverse }} ; INC LR3 1 ;;
{% if out0_d1 > 1 %}
rows_{{ col }}:
    {{ product(ds, true, col) }}
{% endif %}
    {{ product(ds) }}
{% endfor %}
    HALT ;;
