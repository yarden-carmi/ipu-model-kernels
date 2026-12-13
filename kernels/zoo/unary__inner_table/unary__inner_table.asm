{% macro lut_row(base, i) %}
    {# The LUT load uses the incremented row offset. #}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1
{% endmacro %}
{% macro log_gate(ds, load_table=false) %}
    {# Route tiny inputs through the positive-domain LUT's negative identity path. #}
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_log_floor }}.L ; ACC.ADD.FIRST{% if load_table %} ; {{ lut_row(cr.lut, 0) }} ; SET LR3 CR0{% endif %} ;;
    MULT.RC.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.correction }} LR0 ;;
{% endmacro %}
{% macro transform(ds, prepared=false) %}
{% if act_out0 == 'sqrt' %}
    {# Scale tiny inputs into the normal range before rsqrt.
       The negative-domain output table passes
       the nonnegative product through without rounding tiny roots to zero. #}
{% for i in range(5) %}
    {{ lut_row(cr.lut_rsqrt, i) }}{% if i == 4 %} ; MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ; SET LR13 CR0 ;;
    {# Keep x resident in R_CYCLIC; only the rsqrt result crosses XMEM. #}
    LD.MULT R0 LR0 {{ cr.correction }} ;;
{% for i in range(5) %}
    {{ lut_row(cr.lut, i) }}{% if i < 2 %} ; MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if not single %} ; SET LR13 CR0{% endif %}
{% elif gate %}
{% if not prepared %}
    {{ log_gate(ds) }}
{% endif %}
    LD.MULT R1 LR0 {{ cr.correction }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% else %}
{% if not prepared %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endif %}
{% endmacro %}

{% set single = in0_d0 == 1 and in0_d1 <= 128 %}
{% set gate = act_out0 == 'log' %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if not single %}
    SET LR5 CR0{% if in0_d1 > 4096 %} ; SET LR6 CR1{% endif %} ;;
{% endif %}
{% set fused_gate = single and gate %}
{% if gate %}
    LD.MULT R0 LR0 {{ cr.log_floor }} ;;
{% if fused_gate %}
    {{ log_gate(cr.tail, true) }}
{% endif %}
{% endif %}
{% if act_out0 != 'sqrt' %}
{% for i in range(1 if fused_gate else 0, 5) %}
    {{ lut_row(cr.lut, i) }}{% if i == 0 and gate %} ; SET LR3 CR0{% elif i == 1 and gate %} ; INC LR3 128{% elif i == 0 and single %} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
{% endif %}
{% if single %}
    {{ transform(cr.tail, true) }} ; HALT ;;
{% else %}
row:
{% if in0_d1 > 128 and in0_d1 <= 4096 %}
{% for i in range((in0_d1 - 1) // 128) %}
    {{ transform(cr.full) }} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endfor %}
{% elif in0_d1 > 4096 %}
full_row:
    {{ transform(cr.full) }} ; INC LR2 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ cr.chunks }} full_row ;;
{% endif %}
    {{ transform(cr.tail) }} ; INC LR2 1 ; INC LR5 1 ; BEQ LR5 {{ cr.rows }} done ;;
    {% if in0_d1 > 4096 %}SET LR6 CR1 ; {% endif %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ CR0 CR0 row ;;
done:
    HALT ;;
{% endif %}
