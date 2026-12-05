{% macro sq_chunk(ds) %}
LD.MULT R0 LR1 {{ cr.in0 }} ;;
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ;;
{% if out0_d1 % 128 == 0 %}
chunk_loop:
{{ sq_chunk('CR15.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} chunk_loop ;;
{% else %}
row_loop:
SET LR2 CR0 ;;
{% if out0_d1 >= 128 %}
full_chunk_loop:
{{ sq_chunk('CR15.L') }}
INC LR1 1 ; INC LR2 1 ;;
BLT.S LR2 {{ cr.full_chunks }} full_chunk_loop ;;
{% endif %}
{{ sq_chunk(cr.tail_ds ~ '.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} row_loop ;;
{% endif %}
HALT ;;
