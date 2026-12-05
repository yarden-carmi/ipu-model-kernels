{% macro square_row(ds) %}
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
LD.MULT R0 LR1 {{ cr.in0 }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ;;
{% set chunks = (out0_d1 + 127) // 128 %}
{% set total_rows = out0_d0 * chunks %}
{% if total_rows <= 8 %}
{% for row in range(total_rows) %}
{{ square_row(cr.tail_ds ~ '.L' if out0_d1 % 128 and (row + 1) % chunks == 0 else 'CR15.L') }}
{% if not loop.last %}
INC LR1 1 ;;
{% endif %}
{% endfor %}
{% elif out0_d1 % 128 == 0 %}
row_loop:
{{ square_row('CR15.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} row_loop ;;
{% else %}
group_loop:
{% if out0_d1 >= 128 %}
SET LR2 CR0 ;;
full_loop:
{{ square_row('CR15.L') }}
INC LR1 1 ; INC LR2 1 ;;
BLT.S LR2 {{ cr.full_chunks }} full_loop ;;
{% endif %}
{{ square_row(cr.tail_ds ~ '.L') }}
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} group_loop ;;
{% endif %}
HALT ;;
