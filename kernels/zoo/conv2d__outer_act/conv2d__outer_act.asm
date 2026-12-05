{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set candidate = [1, 128 // in0_d3] | max %}
{% set pack = candidate if in0_d2 % candidate == 0 else 1 %}
{% macro offset(reg, n) %}
{% for i in range(0, n|abs, 255) %}
{{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(dy, dx) %}
SET LR10 LR3 ; SET LR11 LR4 ; SET LR8 LR5 ;;
{{ offset('LR10', dy) }}{{ offset('LR11', dx) }}{{ offset('LR8', dy * in0_d3 + dx) }}
BLT.S LR10 CR0 skip_{{dy+1}}_{{dx+1}} ;;
BGE.S LR10 {{cr.height}} skip_{{dy+1}}_{{dx+1}} ;;
BLT.S LR11 CR0 skip_{{dy+1}}_{{dx+1}} ;;
BGE.S LR11 {{cr.width}} skip_{{dy+1}}_{{dx+1}} ;;
LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
LD.MULT R0 LR9 {{cr.weights}} ;;
MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR6 {{full}} ; INC LR9 1 ; LD.MULT R1 LR9 {{cr.weights}} ;;
MULT.RC.VV LR0 R1 0 LR0 {{full}} {{qi}} ; AGG.SUM LR6 {{full}} ; INC LR9 1 ; B end_{{dy+1}}_{{dx+1}} ;;
skip_{{dy+1}}_{{dx+1}}:
INC LR9 2 ;;
end_{{dy+1}}_{{dx+1}}:
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR7 CR0 ;;
channel:
SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
SET LR6 CR0 ; SET LR9 LR7 ;;
LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
SET LR13 CR0 ;;
{% if in0_d3 > 128 %}
BEQ LR4 CR0 first_chunk ;;
{{ offset('LR13', in0_d3 - 128) }}
B pixels ;;
first_chunk:
{{ offset('LR13', 128) }}
{% else %}
{{ offset('LR13', in0_d3 * pack) }}
{% endif %}
pixels:
SET LR9 LR7 ;;
INC LR9 2 ;;
{% for dy in [-1,0,1] %}{% for dx in [-1,0,1] %}{{ tap(dy, dx) }}{% endfor %}{% endfor %}
INC LR5 1 ; INC LR4 1 ; INC LR6 1 ;;
BLT.S LR4 {{cr.width}} next_pixel ;;
SET LR4 CR0 ; INC LR3 1 ;;
next_pixel:
BLT.S LR6 LR13 pixels ;;
{% if in0_d3 > 128 %}
BEQ LR4 CR0 store_tail ;;
ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; B stored ;;
store_tail:
ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
stored:
{% else %}
ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
INC LR2 1 ; BLT.S LR3 {{cr.height}} tile ;;
INC LR7 20 ; INC LR1 1 ;;
BLT.S LR1 {{cr.channels}} channel ;;
HALT ;;
