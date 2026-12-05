{% macro root(ds) %}
LD.MULT R0 LR1 {{ cr.in0 }};;
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST;;
{% for _ in range(3) %}
MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD;;
{% endfor %}
MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX;;
ACTIVATE.QUANTIZE rsqrt {{ ds }} {{ cr.qf_in0 }}.L {{ cr.invroot }} LR0;;
LD.MULT.CYCLIC LR0 {{ cr.invroot }} LR0;;
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST;;
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD;;
MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1;;
{% endmacro %}
{% macro square(ds) %}
LD.MULT R0 LR1 {{ cr.in0 }} ;;
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% if numel != 1 %}
SET LR0 CR0 ; SET LR1 CR0 ;;
chunk_loop:
{{ square('CR15.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} chunk_loop ;;
HALT ;;
{% else %}
SET LR0 CR0;;
LD.LUT 0 {{ cr.lut_rsqrt }} LR0;;
INC LR0 1;;
LD.LUT 1 {{ cr.lut_rsqrt }} LR0;;
INC LR0 1;;
LD.LUT 2 {{ cr.lut_rsqrt }} LR0;;
INC LR0 1;;
LD.LUT 3 {{ cr.lut_rsqrt }} LR0;;
INC LR0 1;;
LD.LUT 4 {{ cr.lut_rsqrt }} LR0;;
SET LR0 CR0 ; SET LR1 CR0;;
{% if out0_d1 % 128 == 0 %}
chunk_loop:
{{ root('CR15.L') }}
INC LR1 1;;
BLT.S LR1 {{ cr.rows }} chunk_loop;;
{% else %}
row_loop:
SET LR2 CR0;;
{% if out0_d1 >= 128 %}
full_chunk_loop:
{{ root('CR15.L') }}
INC LR1 1 ; INC LR2 1;;
BLT.S LR2 {{ cr.full_chunks }} full_chunk_loop;;
{% endif %}
{{ root(cr.tail_ds ~ '.L') }}
INC LR1 1;;
BLT.S LR1 {{ cr.rows }} row_loop;;
{% endif %}
HALT;;
{% endif %}
