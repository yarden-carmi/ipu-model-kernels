{% set ib = (in0_d1 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
{{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
SET LR13 CR0 ;;
channel:
SET LR1 CR0 ; SET LR7 CR0 ;;
row:
SET LR2 CR0 ; SET LR6 LR7 ; SET LR5 LR4 ;;
LD.MULT.CYCLIC LR5 {{ cr.weights }} LR13 ;;
INC LR5 1 ; MULT.RC.VE LR13 CR1 0 LR13 {{ cr.full }}.L {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR13 ;;
MULT.RC.VE LR13 CR1 0 LR13 {{ cr.full }}.L {{ qi }} ; ACC.ADD ;;
{% macro pixel(mode) %}
SET LR5 LR4 ;;
INC LR5 2 ;;
{% for dy in [-1, 0, 1] %}
{% for dx in [-1, 0, 1] %}
{% set tag = mode ~ '_' ~ (dy+1) ~ '_' ~ (dx+1) %}
{% set missing = (mode == 'left' and dx == -1) or ((mode == 'right' or out0_d3 == 1) and dx == 1 and (out0_d3 - 1) * stride + 1 >= in0_d3) %}
{% set can_skip = dy == -1 or (dy == 1 and (out0_d2 - 1) * stride + 1 >= in0_d2) %}
{% if missing %}
{{ offset('LR5', 2 * ib) }}
{% else %}
{% if dy == -1 %}BEQ LR1 CR0 skip_{{tag}} ;;{% endif %}
{% if dy == 1 and (out0_d2 - 1) * stride + 1 >= in0_d2 %}BEQ LR1 {{ cr.y_last }} skip_{{tag}} ;;{% endif %}
SET LR14 LR6 ;;
{{ offset('LR14', (dy * in0_d3 + dx) * ib) }}
{% for b in range(ib) %}
LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR13 ;;
LD.MULT R0 LR5 {{ cr.weights }} ;;
INC LR5 1 ; LD.MULT R1 LR5 {{ cr.weights }} ;;
INC LR5 1 ; MULT.RC.VV LR13 R0 0 LR13 {{ cr.full }}.L {{ qi }} ; AGG.SUM LR2 {{ cr.full }}.L ;;
MULT.RC.VV LR13 R1 0 LR13 {{ cr.full }}.L {{ qi }} ; AGG.SUM LR2 {{ cr.full }}.L ;;
{% if not loop.last %}INC LR14 1 ;;{% endif %}
{% endfor %}
{% if can_skip %}
B end_{{tag}} ;;
skip_{{tag}}:
{{ offset('LR5', 2 * ib) }}
end_{{tag}}:
{% endif %}
{% endif %}
{% endfor %}
{% endfor %}
{% if stride * ib <= 255 %}
INC LR6 {{ stride * ib }} ; INC LR2 1 ;;
{% else %}
{{ offset('LR6', stride * ib) }}
INC LR2 1 ;;
{% endif %}
{% endmacro %}
{{ pixel('left') }}
{% if out0_d3 > 2 %}
pixel_middle:
{{ pixel('middle') }}
BLT.S LR2 {{ cr.x_last }} pixel_middle ;;
{% endif %}
{% if out0_d3 > 1 %}{{ pixel('right') }}{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
INC LR3 1 ;;
{{ offset('LR7', stride * in0_d3 * ib) }}
INC LR1 1 ; BLT.S LR1 {{ cr.y_last }} row ;;
{{ offset('LR4', 2 + 18 * ib) }}
INC LR0 1 ; BLT.S LR0 {{ cr.c_last }} channel ;;
HALT ;;
