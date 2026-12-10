{% macro lut_row(i) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endmacro %}

{% macro transform(ds) %}
{% if act_out0 == 'sqrt' %}
    SET LR13 CR0 ;;
    {% for i in range(5) %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR13 ; INC LR13 1 ;; {% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR0 {{ cr.correction }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    {% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- elif act_out0 == 'log' %}
    # Route values near zero through the positive LUT's negative identity path.
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_log_floor }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.correction }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.correction }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- endif %}
{%- endmacro %}

    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR13 CR0 ; SET LR2 CR0 ;;
{% if act_out0 != 'sqrt' %}
{% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
{% endif %}
{% if act_out0 == 'log' %}
    LD.MULT R0 LR0 {{ cr.log_floor }} ; INC LR3 128 ;;
{% endif %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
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
