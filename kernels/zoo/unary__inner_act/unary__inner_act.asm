{% set chunks = (out0_d1 + 127) // 128 %}
{% macro emit(ds, fetch, branch='') %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% if fetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %}{{ branch }} ;;
{% endmacro %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR3 ; INC LR3 1 ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.recip }} LR0{% if out0_d0 == 1 %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% if out0_d0 > 1 %}
row:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if chunks - 1 > 32 %}
    SET LR5 CR0 ;;
chunk:
    {{ emit(cr.ds_pair, true, ' ; INC LR5 1 ; BLT.S LR5 ' ~ cr.full_end ~ ' chunk') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ emit(cr.ds_pair, true) }}
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    {{ emit(cr.tail, false, ' ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 ' ~ cr.outer_end ~ ' row') }}
{% else %}
    {{ emit(cr.tail, false, ' ; HALT') }}
{% endif %}
{% if out0_d0 > 1 %}
    HALT ;;
{% endif %}
