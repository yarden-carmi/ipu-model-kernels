{# Re-encode the reciprocal in the numerator's format for the shared MULT QF. #}
{# Clamp positive overflow before Nx8 storage: an all-infinite row has no finite scale. #}
{% macro product(ds, next_row, control='', first=false) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST{% if first %} ; LD.MULT R1 LR0 {{ cr.limit }}{% endif %} ;;
    MULT.EE LR6 {{ cr.negative_cap_factor }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.clamped }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.clamped }} LR6 ;;
    MULT.RC.VE LR6 {{ cr.minus_two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if next_row %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}{{ control }} ;;
{% endmacro %}
{% macro full_chunks(tag, chunks) %}
{% if chunks > 1 %}
    SET LR4 CR0 ;;
{{ tag }}:
    {{ product(cr.full ~ '.L', true, ' ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 ' ~ (chunks - 1) ~ ' ' ~ tag) }}
{% endif %}
{% endmacro %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; DEC LR2 1 ;;
{# Double the divisor before reciprocal to keep the smallest decoded scalar normal. #}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1{% if i == 4 %} ; MULT.EE LR0 {{ cr.two }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{# Subtract identical signed zeros to get +0, then form the cap seed from its reciprocal. #}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.limit }} LR0 ; LD.MULT R0 LR0 {{ cr.recip }} ;;
{% set chunks = (out0_d1 + 127) // 128 %}
{% set total = out0_d0 * chunks %}
{% if total <= 32 %}
{% for i in range(total) %}
    {{ product(cr.full ~ ('.H' if (i + 1) % chunks == 0 else '.L'), not loop.last, ' ; INC LR2 1', loop.first) }}
{% endfor %}
{% else %}
    LD.MULT R1 LR0 {{ cr.limit }} ;;
{% if out0_d0 > 1 %}
rows:
    {{ full_chunks('row_chunks', chunks) }}
    {{ product(cr.full ~ '.H', true, ' ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 ' ~ (out0_d0 - 1) ~ ' rows') }}
{% endif %}
    {{ full_chunks('final_chunks', chunks) }}
    {{ product(cr.full ~ '.H', false, ' ; INC LR2 1') }}
{% endif %}
    HALT ;;
