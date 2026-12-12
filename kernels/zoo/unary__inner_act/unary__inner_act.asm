{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% macro product(ds, next=true, control='') %}
    # Clamp both signs before the final quantization to prevent wraparound.
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.lower_bound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.lower_bound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if next %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}{{ control }} ;;
{% endmacro %}

    LD.MULT R0 LR0 {{ cr.in1 }} ; DEC LR1 1 ; DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1{% if loop.first %} ; SET LR6 CR1{% endif %} ;;
{% endfor %}
    # Prescale the denominator away from the LUT floor, then restore the reciprocal scale.
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR10 CR1 ;;
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ; LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ; INC LR9 128 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR10 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;

{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ product(cr.tail if (i + 1) % chunks == 0 else cr.full, not loop.last) }}
{% endfor %}
{% elif chunks == 1 or out0_d1 % 128 == 0 %}
linear:
    {{ product(cr.tail, true, ' ; BLT.S LR2 LR8 linear') }}
    {{ product(cr.tail, false) }}
{% else %}
outer:
{% if chunks - 1 <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
full:
    {{ product(cr.full, true, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_chunks ~ ' full') }}
{% endif %}
    {{ product(cr.tail, false, ' ; INC LR4 1 ; BGE.S LR4 LR7 done') }}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; B outer ;;
done:
{% endif %}
    HALT ;;
