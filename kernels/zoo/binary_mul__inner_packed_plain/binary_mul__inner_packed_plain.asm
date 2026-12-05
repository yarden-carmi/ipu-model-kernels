{% macro mul(ds) %}
MULT.RC.VE LR0 LR4 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
{% macro row() %}
{{ mul(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
SUB LR1 LR0 CR1 ; SUB LR6 LR0 CR1 ; SUB LR3 LR0 CR1 ;;
{% if plane > 1 %}
INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endif %}
scale:
LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel:
{% if plane == 1 %}
INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% else %}
{{ mul(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BEQ LR2 {{ cr.inner_end }} final_channel ;;
{% endif %}
{% for i in range(plane - (2 if plane > 1 else 1)) %}
{{ row() }}
{% endfor %}
{% if plane > 1 %}
{{ mul(cr.last_valid) }} ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% else %}
{{ mul(cr.last_valid) }} ; INC LR1 1 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
{% endif %}
INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
B scale ;;
{% if plane > 1 %}
final_channel:
{% for i in range(plane - 2) %}
{{ row() }}
{% endfor %}
{{ mul(cr.last_valid) }} ; INC LR1 1 ;;
{% endif %}
done:
HALT ;;
