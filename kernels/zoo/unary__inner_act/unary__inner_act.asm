{% set chunks = (out0_d1 + 127) // 128 %}
{% macro fetch() %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
{% macro emit(ds, next=false, control='') %}
    # Clamp in the negated domain so overflow does not flip the output sign.
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR6 {{ cr.neg_limit }} 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.neg }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.neg }} LR6 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% if next %} ; {{ fetch() }} ; INC LR2 1{% endif %}{{ control }} ;;
{% endmacro %}
{% macro lut(i) %}LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1{% endmacro %}
{% macro scalar() %}MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L{% endmacro %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    {{ lut(0) }} ; {{ scalar() }} ; ACC.ADD.FIRST ;;
    # Round a zero difference through NX8 to get a minimum positive divisor guard.
    {{ scalar() }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L {{ cr.recip }} LR0{% if out0_d0 == 1 %} ; {{ fetch() }}{% endif %} ;;
    LD.MULT R1 LR0 {{ cr.recip }} ;;
    MULT.EE LR6 {{ cr.zero_guard }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.unit }} LR0 ;;
    {{ lut(1) }} ; {{ scalar() }} ; ACC.ADD.FIRST ;;
    {{ lut(2) }} ; MULT.EE LR6 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.SUB ;;
{% for i in range(3, 5) %}
    {{ lut(i) }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR0 {{ cr.unit }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% if out0_d0 > 1 %}
row:
    {{ fetch() }} ;;
{% endif %}
{% if chunks - 1 > 32 %}
    SET LR5 CR0 ;;
chunk:
    {{ emit(cr.ds_pair ~ '.L', true, ' ; INC LR5 1 ; BLT.S LR5 ' ~ cr.full_end ~ ' chunk') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ emit(cr.ds_pair ~ '.L', true) }}
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    {{ emit(cr.tail ~ '.L', false, ' ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 ' ~ cr.outer_end ~ ' row') }}
    HALT ;;
{% else %}
    {{ emit(cr.tail ~ '.L', false, ' ; HALT') }}
{% endif %}
