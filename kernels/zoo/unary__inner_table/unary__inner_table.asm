{% macro lut_row(base, i) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1
{% endmacro %}
{% macro log_gate(ds, load_table=false) %}
    {# Below the positive table's first bin, use its negative identity path. #}
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_log_floor }}.L ; ACC.ADD.FIRST{% if load_table %} ; {{ lut_row(cr.lut, 0) }} ; SET LR3 CR0{% endif %} ;;
    MULT.RC.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.correction }} LR0 ;;
{% endmacro %}
{% macro transform(ds, gate_ready=false) %}
{% if act_out0 == 'sqrt' %}
    {# The generic LUT cannot resolve subnormal inputs. Preserve the seed's
       scaled rsqrt/product path. The negative-domain output table passes
       the nonnegative product through without rounding tiny roots to zero. #}
{% for i in range(5) %}
    {{ lut_row(cr.lut_rsqrt, i) }} ;;
{% endfor %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR0 {{ cr.correction }} ;;
{% for i in range(8) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %}{% if i < 5 %} ; {{ lut_row(cr.lut, i) }}{% elif i == 6 %} ; SET LR13 CR0{% elif i == 7 %} ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %}{% if not loop.last %} ;;
{% endif %}
{% endfor %}
{% elif act_out0 == 'log' %}
{% if not gate_ready %}
    {{ log_gate(ds) }}
{% endif %}
    LD.MULT R1 LR0 {{ cr.correction }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ ds }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% else %}
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR13 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% set single = in0_d0 <= 128 %}
{% if not single and act_out0 != 'log' %}
    SET LR5 CR0 ; SET LR6 CR1 ;;
{% endif %}
{% set fused_gate = single and act_out0 == 'log' %}
{% if act_out0 == 'log' %}
    LD.MULT R0 LR0 {{ cr.log_floor }}{% if not single %} ; SET LR5 CR0 ; SET LR6 CR1{% endif %} ;;
{% endif %}
{% if fused_gate %}
    {{ log_gate(cr.tail, true) }}
{% endif %}
{% if act_out0 != 'sqrt' %}
{% for i in range(1 if fused_gate else 0, 5) %}
    {{ lut_row(cr.lut, i) }}{% if i == 0 and act_out0 == 'log' %} ; SET LR3 CR0{% elif i == 1 and act_out0 == 'log' %} ; INC LR3 128{% elif i == 0 and single %} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% endif %} ;;
{% endfor %}
{% endif %}
{% if single %}
    {{ transform(cr.tail, fused_gate) }} ; HALT ;;
{% else %}
row:
{% if in0_d0 > 128 %}
full_row:
{% if act_out0 != 'log' and act_out0 != 'sqrt' %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    {{ transform(cr.full) }} ; INC LR2 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ cr.chunks }} full_row ;;
{% endif %}
{% if act_out0 != 'log' and act_out0 != 'sqrt' %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    {{ transform(cr.tail) }} ; INC LR2 1 ; INC LR5 1 ; BEQ LR5 {{ cr.rows }} done ;;
    SET LR6 CR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ CR0 CR0 row ;;
done:
    HALT ;;
{% endif %}
