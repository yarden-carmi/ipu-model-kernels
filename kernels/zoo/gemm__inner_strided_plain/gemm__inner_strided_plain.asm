{% set full = cr.tail ~ '.L' %}
{% set s = cr.qf_out0 ~ '.L' %}
SET LR0 CR0 ; SET LR4 CR0 ;;
{# pass-through probe: input row r -> output row r, for r = 0, 1 #}
LD.MULT R0 LR0 {{ cr.in0 }} ;;
SET LR5 CR0 ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.out0 }} LR4 ;;
LD.MULT R0 LR5 {{ cr.in0 }} ;;
INC LR4 1 ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.out0 }} LR4 ;;
HALT ;;
