{% set full = cr.vector ~ '.L' %}
{% set tail = cr.vector ~ '.H' %}
{% macro product(ds, next=true, control='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.negative_limit }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.recip }} LR7 ;;
    MULT.EE LR9 {{ cr.negative_limit }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.negative_one }} 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if next %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %}{{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1{% if i %} ; INC LR1 1{% else %} ; SET LR3 CR0 ; DEC LR2 1{% endif %} ;;
{% endfor %}
    # Generate a unit lane to multiply by the clamp bound.
    MULT.VE LR0 CR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR1 CR0 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ; DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
{% endfor %}
    # Prescale the denominator to avoid the reciprocal's subnormal path.
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SET LR4 CR0 ; SET LR7 CR1 ;;
{% set chunks = (in0_d1 + 127) // 128 %}
{% set total = in0_d0 * chunks %}
{% if total <= 32 %}
{% for i in range(total) %}
    {{ product(tail if (i + 1) % chunks == 0 else full, not loop.last) }}
{% endfor %}
{% else %}
{% set body = chunks - 1 %}
{% macro row(next) %}
{% if body <= 32 %}
{% for j in range(body) %}
    {{ product(full) }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
chunks_{{ 'more' if next else 'last' }}:
    {{ product(full, true, ' ; INC LR5 1 ; BLT.S LR5 LR11 chunks_' ~ ('more' if next else 'last')) }}
{% endif %}
    {{ product(tail, next, ' ; INC LR4 1 ; BLT.S LR4 LR10 rows' if next else '') }}
{% endmacro %}
{% if in0_d0 > 1 %}
rows:
    {{ row(true) }}
{% endif %}
    {{ row(false) }}
{% endif %}
    HALT ;;
