{% set chunks = (out0_d1 + 127) // 128 %}
{% macro fetch() %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
{% macro row(ds, prefetch, control='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR6 {{ cr.neg_limit }} 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.neg }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR6 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% if prefetch %} ; INC LR2 1 ; {{ fetch() }}{% endif %}{{ control }} ;;
{% endmacro %}
{% macro scalar() %}MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L{% endmacro %}
{% macro lut(i) %}LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1{% endmacro %}
    # Seed the clamp's constant source without reloading a staged divisor.
    MULT.EE LR6 {{ cr.zero_guard }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.zero }} LR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    {{ lut(0) }} ; {{ scalar() }} ; ACC.ADD.FIRST ;;
    {{ fetch() }} ;;
    {{ lut(1) }} ; MULT.EE LR6 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.SUB ;;
{% for i in range(2, 5) %}
    {{ lut(i) }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR0 {{ cr.zero }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% macro full_chunks(label) %}
{% if chunks - 1 > 32 %}
    SET LR5 CR0 ;;
{{ label }}:
    {{ row(cr.ds_pair ~ '.L', true, ' ; INC LR5 1 ; BLT.S LR5 ' ~ cr.full_end ~ ' ' ~ label) }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ row(cr.ds_pair ~ '.L', true) }}
{% endfor %}
{% endif %}
{% endmacro %}
{% if out0_d0 > 1 %}
outer:
    {{ full_chunks('inner') }}
    {{ row(cr.tail ~ '.L', true, ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.outer_end ~ ' outer') }}
{% endif %}
    {{ full_chunks('inner_last') }}
    {{ row(cr.tail ~ '.L', false, ' ; HALT') }}
