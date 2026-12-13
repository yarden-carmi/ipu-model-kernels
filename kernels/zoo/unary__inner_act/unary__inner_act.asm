{% set chunks = (out0_d1 + 127) // 128 %}
{# Clamp the negated product before restoring gain, then clamp the other sign. #}
{% macro product(ds, prefetch=false, inner=false, outer=false) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE {{ lr.second_row }} {{ cr.bound }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scaled }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.gain }} 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE {{ lr.second_row }} {{ cr.bound }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if prefetch %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}{% if inner %} ; INC LR4 1 ; BLT.S LR4 {{ lr.inner_end }} inner{% endif %}{% if outer %} ; INC LR3 1 ; BLT.S LR3 {{ lr.outer_end }} outer{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR3 CR0 ; DEC LR2 1 ; SET LR13 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR13{% if i %} ; INC LR13 1{% endif %} ;;
{% endfor %}
    {# Derive a clamp limit from the magnitude of reciprocal(0). #}
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.limit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.limit }} ;;
    MULT.EE {{ lr.second_row }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.EE {{ lr.second_row }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.limit }} LR0 ;;
    {# Keep the scaled reciprocal resident; restore the gain after the product. #}
    MULT.EE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.inverse }} LR0 ; LD.MULT R1 LR0 {{ cr.limit }} ;;
    LD.MULT R0 LR0 {{ cr.inverse }} ;;
{% if out0_d0 > 1 %}
outer:
{% endif %}
{% if chunks > 32 %}
    SET LR4 CR0 ;;
inner:
    {{ product(cr.full, true, true) }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ product(cr.full, true) }}
{% endfor %}
{% endif %}
    {{ product(cr.tail, out0_d0 > 1, false, out0_d0 > 1) }}
    HALT ;;
