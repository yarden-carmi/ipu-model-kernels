{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
{{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR11 CR0 ; SET LR15 CR0 ;;
channel:
SET LR2 CR0 ; SET LR15 CR0 ;;
row:
SET LR3 CR0 ; SET LR4 LR15 ;;
chunk:
SET LR12 CR0 ; SET LR8 LR11 ;;
LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ; INC LR8 1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
pixel:
SET LR8 LR11 ;;
INC LR8 1 ;;
{% for dy in [-1,0,1] %}
{% for dx in [-1,0,1] %}
{% set tag = (dy+1) ~ '_' ~ (dx+1) %}
{% if dy == -1 %}BEQ LR2 CR0 skip_{{tag}} ;;{% endif %}
{% if dy == 1 %}BEQ LR2 {{ cr.ymax }} skip_{{tag}} ;;{% endif %}
{% if dx == -1 %}BEQ LR3 CR0 skip_{{tag}} ;;{% endif %}
{% if dx == 1 %}BEQ LR3 {{ cr.xmax }} skip_{{tag}} ;;{% endif %}
{% set off = dy * in0_d3 + dx %}
{% if off %}
SET LR7 LR4 ;;
{{ 'INC' if off > 0 else 'DEC' }} LR7 {{ off | abs }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% else %}
SET LR7 LR4 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% endif %}
LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ cr.cmask }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ cr.cmask }}.L ; INC LR8 1 ; B next_{{tag}} ;;
skip_{{tag}}:
INC LR8 2 ;;
next_{{tag}}:
{% endfor %}
{% endfor %}
INC LR3 1 ; INC LR4 1 ; INC LR12 1 ;;
BGE.S LR3 {{ cr.width }} store ;;
BLT.S LR12 {{ cr.n128 }} pixel ;;
store:
{% if out0_d3 % 128 %}
BLT.S LR3 {{ cr.width }} full_store ;;
ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B stored ;;
full_store:
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
INC LR1 1 ;;
BLT.S LR3 {{ cr.width }} chunk ;;
INC LR2 1 ; ADD LR15 LR15 {{ cr.width }} ;;
BLT.S LR2 {{ cr.height }} row ;;
ADD LR11 LR11 {{ cr.block }} ;;
BLT.S LR11 {{ cr.wend }} channel ;;
HALT ;;
