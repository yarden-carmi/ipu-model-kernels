{% set chunks = (out0_d1 + 127) // 128 %}
{# Scale numerator and denominator together to keep extreme products finite.
   Clamp both signs before storing; the first clamp works on the negated quotient. #}
{% macro product(ds, ahead=false, branch='') %}
    MULT.RC.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scaled }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR5 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scaled }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST{% if ahead %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    MULT.EE LR5 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR2{% if i %} ; INC LR2 1{% endif %}{% if i == 0 %} ; SET LR4 CR0{% elif i == 1 %} ; DEC LR4 1{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.tail }}.H {{ cr.qf_in0 }}.L {{ cr.limit }} LR0 ; SET LR5 CR0 ;;
    LD.MULT R1 LR0 {{ cr.limit }} ; INC LR5 128 ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.tail }}.H {{ cr.qf_in0 }}.L {{ cr.inverse }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.inverse }} ;;
{% if out0_d0 > 1 %}
rows:
{% endif %}
{% if chunks > 32 %}
    SET LR3 CR0 ;;
interior:
    {{ product(cr.full, true, ' ; INC LR3 1 ; BLT.S LR3 ' ~ lr.interior ~ ' interior') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full, true) }}
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    {{ product(cr.tail, true, ' ; BLT.S LR1 ' ~ lr.end ~ ' rows') }}
    {# Process the last logical row without fetching past the input. #}
{% if chunks > 32 %}
    SET LR3 CR0 ;;
last_interior:
    {{ product(cr.full, true, ' ; INC LR3 1 ; BLT.S LR3 ' ~ lr.interior ~ ' last_interior') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full, true) }}
{% endfor %}
{% endif %}
{% endif %}
    {{ product(cr.tail) }}
    HALT ;;
