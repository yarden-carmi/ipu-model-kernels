{% macro load_lut(base) %}
{% for i in range(5) %}
 LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1 ;;
{% endfor %}
{% endmacro %}

{% macro transform(ds, advance='', control='') %}
{% if act_out0 == 'sqrt' %}
    {% set work_ds = cr.full if out0_d1 == 1 else ds %}
    # Range reduction: sqrt(x) = (x*r) / sqrt((x*r)*r) for any r > 0.
    SET LR13 CR0 ;;
    {{ load_lut(cr.lut_rsqrt) }}
    {% if out0_d1 == 1 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ work_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ work_ds }}.L {{ cr.qf_in0 }}.L {{ cr.root_work }} LR0 ;;
    {% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ work_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ work_ds }}.L {{ cr.qf_in0 }}.L {{ cr.root_work }} LR0 ;;
    {% endif %}
    {% if out0_d1 == 1 %}LD.MULT.CYCLIC LR0 {{ cr.root_work }} LR0{% else %}LD.MULT R0 LR0 {{ cr.root_work }}{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ work_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ work_ds }}.L {{ cr.qf_in0 }}.L {{ cr.root_work }} LR4 ;;
    {% if out0_d1 == 1 %}LD.MULT R0 LR4 {{ cr.root_work }}{% else %}LD.MULT.CYCLIC LR4 {{ cr.root_work }} LR6{% endif %} ; SET LR13 CR0 ;;
    {{ load_lut(cr.lut) }}
    MULT.RC.VV {% if out0_d1 == 1 %}LR0{% else %}LR6{% endif %} R0 0 LR0 {{ work_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ work_ds }}.L {{ cr.qf_in0 }}.L {{ cr.root_work }} LR5 ;;
    {% if out0_d1 == 1 %}
    LD.MULT R1 LR5 {{ cr.root_work }} ; SET LR13 LR12 ;;
    {% else %}
    LD.MULT.CYCLIC LR5 {{ cr.root_work }} LR7 ; SET LR13 LR12 ;;
    {% endif %}
    {{ load_lut('CR0') }}
    {% if out0_d1 == 1 %}MULT.EE LR6 CR1{% else %}MULT.RC.VE LR7 CR1{% endif %} 0 LR0 {{ work_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE reciprocal {{ work_ds }}.L {{ cr.qf_in0 }}.L {{ cr.root_work }} LR5 ;;
    {% if out0_d1 == 1 %}
    LD.MULT.CYCLIC LR5 {{ cr.root_work }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    {%- else %}
    LD.MULT R0 LR5 {{ cr.root_work }} ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    {%- endif %}
{%- elif act_out0 == 'log' %}
    # Route values near zero through the positive LUT's negative identity path.
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_log_floor }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.correction }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.correction }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endif %}
    {{- advance }}{{ control }} ;;
{%- endmacro %}

{% set chunks = (out0_d1 + 127) // 128 %}
{% set scalar_root = act_out0 == 'sqrt' and out0_d1 == 1 %}
{% set next = ('' if scalar_root else ' ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0') ~ ' ; INC LR2 1 ; INC LR1 1' %}
    {% if not scalar_root %}LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; {% endif %}SET LR13 CR0 ; SET LR2 CR0{% if out0_d0 * chunks > 1 %} ; SET LR1 CR1{% endif %} ;;
{% if act_out0 != 'sqrt' %}{{ load_lut(cr.lut) }}{% else %}
    SET LR4 CR1 ; SET LR5 CR1 ; INC LR6 128 ;;
    INC LR5 1 ; ADD LR7 LR6 LR6 ;;
{% endif %}
{% if act_out0 == 'log' %}
    LD.MULT R0 LR0 {{ cr.log_floor }} ; INC LR3 128 ;;
{% endif %}
{% if chunks == 1 or out0_d1 % 128 == 0 %}
{% if out0_d0 * chunks > 1 %}
rows:
    {{ transform(cr.tail, next, ' ; BLT.S LR1 ' ~ cr.row_count ~ ' rows') }}
{% endif %}
    {{ transform(cr.tail, control=' ; HALT') }}
{% else %}
{% if out0_d0 > 1 %}
rows:
{% for i in range(chunks - 1) %}
    {{ transform(cr.full, next) }}
{% endfor %}
    {{ transform(cr.tail, next, ' ; BLT.S LR1 ' ~ cr.row_count ~ ' rows') }}
{% endif %}
{% for i in range(chunks - 1) %}
    {{ transform(cr.full, next) }}
{% endfor %}
    {{ transform(cr.tail, control=' ; HALT') }}
{% endif %}
