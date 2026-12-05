{% macro root_row(ds) %}
LD.MULT R0 LR1 {{ cr.in0 }} ;;
{# sqrt(x) = 2*x*rsqrt(4*x); keep the factor in the input QF. #}
{% for i in range(4) %}
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %} ;;
{% endfor %}
MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ;;
ACTIVATE.QUANTIZE rsqrt {{ ds }} {{ cr.qf_in0 }}.L {{ cr.inv_root }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.inv_root }} LR0 ;;
{% for i in range(2) %}
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if i == 0 %}.FIRST{% endif %} ;;
{% endfor %}
MULT.RC.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% macro process_row(ds) %}
{% if format == 'e1' %}
{{ root_row(ds) }}
{% else %}
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
LD.MULT R0 LR1 {{ cr.in0 }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endif %}
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ;;
{% if format == 'e1' %}
{% for i in range(5) %}
LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
{% if not loop.last %}
INC LR0 1 ;;
{% endif %}
{% endfor %}
SET LR0 CR0 ;;
{% endif %}
{% if out0_d1 % 128 == 0 %}
row_loop:
{{ process_row('CR15.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} row_loop ;;
{% else %}
group_loop:
{% if out0_d1 >= 128 %}
SET LR2 CR0 ;;
full_loop:
{{ process_row('CR15.L') }}
INC LR1 1 ; INC LR2 1 ;;
BLT.S LR2 {{ cr.full_chunks }} full_loop ;;
{% endif %}
{{ process_row(cr.tail_ds ~ '.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} group_loop ;;
{% endif %}
HALT ;;
