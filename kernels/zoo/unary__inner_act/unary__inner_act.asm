{% set chunks = (out0_d1 + 127) // 128 %}
{% macro row(ds, next=true, control='') %}
    {# Guard the half quotient against overflow before output autoscaling. #}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.counts }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.clip_bound }} 0 LR0 {{ cr.counts }}.L {{ cr.qf_in0 }}.L ; ACC.MAX
    ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.clip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.clip }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.neg_two }} 0 LR0 {{ cr.counts }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8
    ; INC LR8 1 {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %}
    {{ control }} ;;
{% endmacro %}
{% macro lut_row(i, base) %}
    LD.LUT {{ i }} {{ base }} LR3 ; INC LR3 1
{% endmacro %}
{% for i in range(5) %}
    {{ lut_row(i, cr.lut_exp2) }}
    {% if loop.last %}; MULT.RC.VE LR0 CR0 0 LR0 {{ cr.counts }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
    {# exp2(0) supplies a lane value of exactly one for the clamp bound. #}
    ACTIVATE.QUANTIZE exp2 {{ cr.counts }}.H {{ cr.qf_in0 }}.L {{ cr.clip }} LR0 ; SET LR3 CR0 ; DEC LR8 1 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.clip }} ; INC LR9 128 ;;
{% for i in range(5) %}
    {{ lut_row(i, cr.lut_reciprocal) }}
    {% if loop.last %}; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.counts }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.counts }}.L {{ cr.qf_in1 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.counts }}.H {{ cr.qf_in0 }}.L {{ cr.inverse }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.inverse }} ;;
{% if out0_d0 > 1 %}
group:
{% endif %}
{% if chunks > 32 %}
    SET LR5 CR0 ;;
chunk:
    {{ row(cr.counts, true, '; INC LR5 1 ; BLT.S LR5 ' ~ cr.last_chunk ~ ' chunk') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ row(cr.counts) }}
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    BEQ LR4 {{ cr.last_group }} finish ;;
    {{ row(cr.tail, true, '; INC LR4 1 ; B group') }}
finish:
{% endif %}
    {{ row(cr.tail, false, '; HALT') }}
