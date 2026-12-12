{% macro lut_row(base, i) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1
{% endmacro %}
{% macro load_lut(base, start=0, seed_log=false) %}
{% for i in range(start, 5) %}
    {{ lut_row(base, i) }}{% if seed_log and i == 4 %} ; {{ log_seed() }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro log_seed() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_log_floor }}.L ; ACC.ADD.FIRST
{% endmacro %}

{% macro transform(ds, prepared=false) %}
{% if act_out0 == 'sqrt' %}
{% if not prepared %}
    SET LR13 CR0 ;;
    {{ load_lut(cr.lut_rsqrt) }}
{% endif %}
    # Scale the rsqrt argument away from its subnormal epsilon, then form
    # sqrt(x) as four copies of x * rsqrt(16*x). Reuse the loaded input row.
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR0 {{ cr.correction }} ;;
{% for i in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %} ; {{ lut_row(cr.lut, i) }} ;;
{% endfor %}
    {{ lut_row(cr.lut, 4) }} ;;
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- elif act_out0 == 'log' %}
    # Route values near zero through the positive LUT's negative identity path.
{% if not prepared %}
    LD.MULT R0 LR0 {{ cr.log_floor }} ;;
    {{ log_seed() }} ;;
{% endif %}
    MULT.RC.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.correction }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.correction }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endif %}
{%- endmacro %}

{% set single_row = in0_d0 == 1 and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if not single_row %}
    SET LR5 CR0 ;;
{% endif %}
{% if act_out0 == 'log' %}
    SET LR3 CR0 ;;
    INC LR3 128{% if single_row %} ; LD.MULT R0 LR0 {{ cr.log_floor }}{% endif %} ;;
{% endif %}
{% if act_out0 == 'sqrt' %}
{% if single_row %}
    {{ load_lut(cr.lut_rsqrt) }}
{% endif %}
{% else %}
    {{ load_lut(cr.lut, seed_log=act_out0 == 'log' and single_row) }}
{% endif %}
{% if single_row %}
    {{ transform(cr.tail, true) }} ; HALT ;;
{% else %}
row:
    SET LR6 CR1 ;;
    BEQ LR6 {{ cr.chunks }} tail ;;
full_row:
    {{ transform(cr.full) }} ;;
    INC LR2 1 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ cr.chunks }} full_row ;;
tail:
    {{ transform(cr.tail) }} ;;
    INC LR2 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.rows }} done ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ CR0 CR0 row ;;
done:
    HALT ;;
{% endif %}
