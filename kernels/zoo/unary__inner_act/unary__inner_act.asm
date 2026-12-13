{% macro product(ds, load_next, extra='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% if load_next %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
    MULT.EE LR6 {{ cr.negative_limit }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{{ extra }} ;;
{% endmacro %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro full_chunks(tag) %}
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full, true) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
{{ tag }}:
    {{ product(cr.full, true, ' ; INC LR4 1 ; BLT.S LR4 LR13 ' ~ tag) }}
{% endif %}
{% endmacro %}

{# The encoded zero expands to 2^-127. Scale it to a unit in R1 for
   the finite lower bound that anchors output scale on overflow rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.LUT 0 {{ cr.lut_reciprocal }} LR3 ; SET LR3 CR0 ; DEC LR1 1 ; SET LR5 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
{% for i in range(1, 5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1{% if loop.first %} ; SET LR6 CR0{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.recip }} ; INC LR6 128 ;;
    MULT.EE LR6 {{ cr.unit_gain }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
{# Double before the lookup to bypass its subnormal correction, then
   restore the factor of two once before broadcasting the reciprocal. #}
    MULT.VE LR0 {{ cr.twice }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR0 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.twice }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% if in0_d0 > 1 %}
row:
    {{ full_chunks('chunk') }}
    {{ product(cr.tail, true, ' ; INC LR5 1 ; BLT.S LR5 LR14 row') }}
{% endif %}
    {{ full_chunks('last_chunk') }}
    {{ product(cr.tail, false, ' ; HALT') }}
