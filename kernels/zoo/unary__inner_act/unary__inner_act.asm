{% set chunks = (out0_d1 + 127) // 128 %}
{% macro row(ds, next=true, control='') %}
    {# Keep the half quotient finite at the positive overflow limit so the
       output store can determine a valid row scale. #}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.store_counts }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR9 {{ cr.clip_bound }} 0 LR0 {{ cr.store_counts }}.L {{ cr.qf_in0 }}.L ; ACC.MAX
    ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.clip }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.clip }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 {{ cr.neg_two }} 0 LR0 {{ cr.store_counts }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8
    ; INC LR8 1 {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}
    {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
{% macro load_lut(base) %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR3 ; INC LR3 1 ;;
{% endfor %}
{% endmacro %}
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    {{ load_lut(cr.lut_exp2) }}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.store_counts }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE exp2 {{ cr.store_counts }}.H {{ cr.qf_in0 }}.L {{ cr.clip }} LR0
    ; SET LR3 CR0 ; SET LR9 CR0 ;;
    LD.MULT R1 LR0 {{ cr.clip }} ; INC LR9 128 ;;
    {{ load_lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.store_counts }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.store_counts }}.L {{ cr.qf_in1 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.store_counts }}.H {{ cr.qf_in0 }}.L {{ cr.inverse }} LR0
    ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
    ;;
    LD.MULT R0 LR0 {{ cr.inverse }} ;;
{% if out0_d0 > 1 %}
group:
{% endif %}
{% if chunks > 32 %}
    SET LR5 CR0 ;;
chunk:
    {{ row(cr.store_counts, true, '; INC LR5 1 ; BLT.S LR5 ' ~ cr.last_chunk ~ ' chunk') }}
{% else %}
{% for i in range(chunks - 1) %}
    {{ row(cr.store_counts) }}
{% endfor %}
{% endif %}
{% if out0_d0 > 1 %}
    BEQ LR4 {{ cr.last_group }} finish ;;
    {{ row(cr.tail, true, '; INC LR4 1 ; B group') }}
finish:
{% endif %}
    {{ row(cr.tail, false, '; HALT') }}
