{% set full = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{% endmacro %}
{% macro copy(base, offset, qf, ds) %}
LD.MULT R0 {{ offset }} {{ base }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qf }}.L ; ACC.ADD.FIRST ; {{ store(ds) }} ;;
{% endmacro %}

SET LR10 CR1 ; LD.MULT.CYCLIC LR0 {{ cr.fill_terms }} LR0 ;;
LD.MULT.CYCLIC LR10 {{ cr.fill_terms }} LR9 ; ADD LR11 LR9 LR9 ;;
group:
SET LR3 CR0 ;;
chunk:
{# First form x - x*m. Then add the three terms of -FLT_MAX times m.
   Adding +2^104 between the two -2^127 terms keeps the sum finite. #}
LD.MULT R0 LR1 {{ cr.in0 }} ;;
LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR11 ; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
MULT.RC.VV LR9 R1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; {{ store(full) }} ;;
INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
BLT.S LR3 {{ cr.chunks }} chunk ;;
{{ copy(cr.border_col, 'LR4', cr.qf_border_col, tail) }}
INC LR4 1 ; INC LR2 1 ; BLT.S LR1 LR8 group ;;

bottom:
{{ copy(cr.border_row, 'LR5', cr.qf_border_row, full) }}
INC LR5 1 ; INC LR2 1 ;;
BLT.S LR5 {{ cr.chunks }} bottom ;;
{{ copy(cr.border_row, 'LR5', cr.qf_border_row, tail) }}
HALT ;;
