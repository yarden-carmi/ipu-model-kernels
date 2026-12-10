{% macro lut_row(i) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endmacro %}

{% macro transform(ds) %}
{% if act_out0 == 'log' %}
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
{% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
{% if act_out0 == 'log' %}
    LD.MULT R0 LR0 {{ cr.log_floor }} ; INC LR3 128 ; SET LR1 CR1 ; BEQ LR2 {{ cr.last_row }} tail ;;
{% else %}
    BEQ LR2 {{ cr.last_row }} tail ; SET LR1 CR1 ;;
{% endif %}
full_row:
    {{ transform(cr.full) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} full_row ;;
tail:
    {{ transform(cr.tail) }} ; HALT ;;
