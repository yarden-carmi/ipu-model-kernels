{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% macro product(ds, next=true, branch='') %}
    # Clamp both signs before quantization: infinities do not set the row scale.
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR6 {{ cr.negative }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST{% if next %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
    MULT.EE LR6 {{ cr.negative }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{{ branch }}{% if not next %} ; HALT{% endif %} ;;
{% endmacro %}
{% macro full_chunks(tag) %}
{% if chunks - 1 <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
{{ tag }}:
    {{ product(cr.full, true, ' ; INC LR4 1 ; BLT.S LR4 LR15 ' ~ tag) }}
{% endif %}
{% endmacro %}

    LD.MULT R0 LR0 {{ cr.in1 }} ; DEC LR2 1 ; DEC LR3 1 ; INC LR6 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
    # Reciprocal of +0 gives 2^127 from the activation's epsilon. Keep it in R1.
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ;;
    # Scale the denominator out of the subnormal range, then undo the scale once.
    MULT.EE LR0 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.EE LR0 {{ cr.prescale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;

{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ product(cr.tail if i % chunks == chunks - 1 else cr.full, i + 1 < rows) }}
{% endfor %}
{% elif out0_d1 % 128 == 0 or chunks == 1 %}
products:
    {{ product(cr.tail, true, ' ; BLT.S LR1 ' ~ cr.last ~ ' products') }}
    {{ product(cr.tail, false) }}
{% else %}
{% if out0_d0 > 1 %}
major:
    {{ full_chunks('full_main') }}
    {{ product(cr.tail, true, ' ; INC LR5 1 ; BLT.S LR5 LR14 major') }}
{% endif %}
    {{ full_chunks('full_final') }}
    {{ product(cr.tail, false) }}
{% endif %}
