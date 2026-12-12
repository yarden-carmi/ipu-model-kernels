{% set full = cr.vector_ds ~ '.L' %}
{% set tail = cr.vector_ds ~ '.H' %}
{% macro lut_segment(i) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro full_chunks(tag) %}
{% if in0_d1 // 128 <= 32 %}
{% for i in range(in0_d1 // 128) %}
        {{ product(full) }}
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
chunks_{{ tag }}:
        {{ product(full, true, ' ; INC LR5 1 ; BLT.S LR5 LR10 chunks_' ~ tag) }}
{% endif %}
{% endmacro %}
    {% macro product(ds, next=true, control='') %}
        # Clamp the negated product, then negate and clamp the other side.
        MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
        MULT.EE LR9 {{ cr.negative_limit }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.recip }} LR7 ;;
        MULT.EE LR9 {{ cr.negative_limit }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.recip }} LR0 ;;
        MULT.RC.VE LR0 {{ cr.negative_one }} 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if next %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1{% endif %}{{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1{% if i %} ; INC LR1 1{% else %} ; SET LR3 CR0 ; DEC LR2 1{% endif %} ;;
{% endfor %}
    # Generate a unit lane for the clamp bound regardless of the input.
    MULT.VE LR0 CR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; SET LR1 CR0 ;;
    LD.MULT R1 LR0 {{ cr.recip }} ; DEC LR1 1 ;;
{% for i in range(5) %}
    {{ lut_segment(i) }}
{% endfor %}
    # Doubling the denominator avoids the reciprocal's subnormal path.
    # Restore the scale on the scalar once, rather than staging every vector.
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; SET LR4 CR0 ; SET LR7 CR1 ;;
{% set total = in0_d0 * ((in0_d1 + 127) // 128) %}
{% if total <= 32 %}
{% for i in range(total) %}
    {{ product(tail if (i + 1) % ((in0_d1 + 127) // 128) == 0 else full, i + 1 < total) }}
{% endfor %}
{% elif in0_d1 % 128 == 0 or in0_d1 <= 128 %}
rows:
    {{ product(tail, true, ' ; BLT.S LR2 ' ~ cr.total_last ~ ' rows') }}
    {{ product(tail, false) }}
{% else %}
{% if in0_d0 > 1 %}
rows:
    {{ full_chunks('body') }}
    {{ product(tail, true, ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.row_last ~ ' rows') }}
{% endif %}
    {{ full_chunks('last') }}
    {{ product(tail, false) }}
{% endif %}
    HALT ;;
