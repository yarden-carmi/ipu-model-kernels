{# Take the reciprocal of 4*d to avoid the subnormal input floor, then
   restore the factor of four on the scalar before streaming numerators. #}
{% macro product(ds, next=true, control='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.lower_bound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.lower_bound }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if next %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}{{ control }} ;;
{% endmacro %}

    LD.MULT R0 LR0 {{ cr.in1 }} ; DEC LR1 1 ; DEC LR5 1 ;;
{% for i in range(5) %}
    INC LR1 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1{% if loop.first %} ; SET LR6 CR1{% endif %} ;;
{% endfor %}
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR10 CR1 ;;
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ; LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.recip }} LR0 ;;
    # d*4 times its reciprocal supplies the near-unity scalar for the clamp.
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR10 ; INC LR9 128 ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR10 {{ cr.recip }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;

{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% if out0_d1 % 128 == 0 or chunks == 1 %}
{% if rows <= 32 %}
{% for i in range(rows) %}
    {{ product(cr.tail, not loop.last) }}
{% endfor %}
{% else %}
rows:
    {{ product(cr.tail, true, ' ; BLT.S LR2 LR8 rows') }}
    {{ product(cr.tail, false) }}
{% endif %}
{% else %}
outer:
{% if chunks - 1 <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
full:
    {{ product(cr.full, true, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_last ~ ' full') }}
    {{ product(cr.full) }}
{% endif %}
{% if out0_d0 > 1 %}
    {{ product(cr.tail, true, ' ; INC LR4 1 ; BLT.S LR4 LR7 outer') }}
    {# Last item: use the same row body without looping or reading past the end. #}
{% if chunks - 1 <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full) }}
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
last_full:
    {{ product(cr.full, true, ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_last ~ ' last_full') }}
    {{ product(cr.full) }}
{% endif %}
{% endif %}
    {{ product(cr.tail, false) }}
{% endif %}
    HALT ;;
