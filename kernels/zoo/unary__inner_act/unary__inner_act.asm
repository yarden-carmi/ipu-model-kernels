{% macro reciprocal(scale, slot) %}
    MULT.EE LR0 {{ scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.s0 }} {{ slot }} ;;
{% endmacro %}
{% macro product(scalar, acc, qf=cr.qf_in0, index='LR15') %}
    MULT.RC.VE {{ index }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ qf }}.L ; ACC.{{ acc }}
{% endmacro %}
{% macro save(act, slot) %}
    ; ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.s0 }} {{ slot }}
{% endmacro %}
    INC LR8 5 ; INC LR3 128 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    {% if i %} INC LR14 1 ;; {% endif %}
    LD.LUT {{ i }} CR10 LR14 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.s0 }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.s0 }} ;;
{% for i in range(5) %}
    {% if i %} INC LR13 1 ;; {% endif %}
    LD.LUT {{ i }} CR10 LR13 ;;
{% endfor %}
    {{ reciprocal(cr.scale_up, 'LR0') }}
    LD.MULT R0 LR0 {{ cr.s0 }} ; INC LR4 1 ; INC LR5 2 ;;
    ADD LR10 LR3 LR3 ;;
    ADD LR15 LR10 LR3 ;;
{% macro row(ds, prefetch) %}
    {# Clip at the largest finite e3 magnitude before undoing the reciprocal scale. #}
    {{ product('LR0', 'ADD.FIRST') }} ;;
    MULT.EE LR3 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.wide }}.L {{ cr.s0 }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.s0 }} LR0 ;;
    {# A wide exponent preserves the clamp in mixed-magnitude rows; its residual restores precision. #}
    {{ product('CR1', 'SUB', cr.wide, 'LR0') }} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.wide }}.L {{ cr.s0 }} LR5 ;;
    LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR3 ;;
    {{ product(cr.neg_one, 'ADD.FIRST', cr.wide, 'LR0') }} ;;
    {{ product('CR1', 'SUB', cr.wide, 'LR3') }} {% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR15 {% endif %} ;;
    MULT.EE LR3 {{ cr.neg_cap }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.MAX {{ save('identity', 'LR5') }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.s0 }} LR0 ;;
    {{ product(cr.neg_scale_up, 'ADD.FIRST', cr.qf_out0, 'LR0') }} ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR2 1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
{% if rows <= 8 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ; INC LR2 1 ;;
{% for i in range(rows) %}
    {{ row(cr.tail if out0_d1 % 128 and (i + 1) % chunks == 0 else cr.full, i + 1 < rows) }}
{% endfor %}
{% else %}
    SET LR12 {{ cr.tail }}.H ;;
{% if out0_d1 % 128 %}
    INC LR11 {{ chunks }} ;;
{% endif %}
next_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ;;
{% if out0_d1 % 128 %}
    INC LR6 1 ;;
    BEQ LR6 LR11 tail_row ;;
{% endif %}
    {{ row(cr.full, false) }}
{% if out0_d1 % 128 %}
    B next_row ;;
tail_row:
    {{ row(cr.tail, false) }}
    SET LR6 CR0 ;;
{% endif %}
    BLT.S LR1 LR12 next_row ;;
{% endif %}
    HALT ;;
