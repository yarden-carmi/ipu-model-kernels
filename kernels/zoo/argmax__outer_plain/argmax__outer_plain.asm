{% set full = 'CR13.L' %}
{% set output_act = act_out0 | default('identity') %}
{% macro anchor() %}
MULT.VE LR12 CR1 0 LR0 {{ full }} CR11.L; AGG.SUM.FIRST LR11 CR12.H;;
{% endmacro %}
SET LR1 CR1; INC LR2 2; INC LR3 3;;
INC LR11 127; INC LR12 128; SET LR4 LR3;;
{% for i in range(5) %}
{% if i %}INC LR5 1; {% endif %}LD.LUT {{ i }} CR7 LR5;;
{% endfor %}
LD.MULT R0 LR0 CR2;;
MULT.EE LR0 CR1 0 LR0 {{ full }} CR8.L; ACC.MAX.FIRST;;
INC LR6 1;;
max_check:
BEQ LR6 LR14 max_ready;;
LD.MULT R0 LR6 CR2;;
INC LR6 1; MULT.EE LR0 CR1 0 LR0 {{ full }} CR8.L; ACC.MAX; BEQ LR0 CR0 max_check;;
max_ready:
SET LR6 CR0; ACTIVATE.QUANTIZE identity {{ full }} CR8.L CR6 LR0;;
LD.MULT R0 LR0 CR6;;
MULT.EE LR0 CR14 0 LR0 {{ full }} CR8.L; ACC.SUB.FIRST;;
gap:
LD.MULT R0 LR6 CR2;;
MULT.EE LR0 CR14 0 LR0 {{ full }} CR8.L; AGG.SUM LR6 CR12.H;;
INC LR6 1;;
BNE LR6 LR14 gap;;
SET LR6 CR0; LD.MULT R1 LR0 CR5; ACTIVATE.QUANTIZE exp2 CR12.L CR9.L CR6 LR2;;
MULT.VE LR12 CR0 0 LR0 {{ full }} CR11.L; ACC.ADD.FIRST;;
{{ anchor() }}
ACTIVATE.QUANTIZE identity {{ full }} CR9.L CR6 LR3;;
LD.MULT R0 LR2 CR6; DEC LR9 1;;
prefix:
INC LR4 1; MULT.EE LR6 CR1 0 LR9 {{ full }} CR9.L; ACC.MAX; ACTIVATE.QUANTIZE identity {{ full }} CR9.L CR6 LR4;;
INC LR6 1;;
BNE LR6 LR14 prefix;;
SET LR4 LR3; SET LR6 CR0;;
gate:
INC LR4 1; LD.MULT R0 LR4 CR6;;
DEC LR4 1; LD.MULT R0 LR4 CR6; MULT.VE LR0 CR1 0 LR0 {{ full }} CR9.L; ACC.ADD.FIRST;;
MULT.VE LR0 CR1 0 LR0 {{ full }} CR9.L; ACC.SUB;;
{{ anchor() }}
ACTIVATE.QUANTIZE identity {{ full }} CR9.L CR6 LR4;;
INC LR6 1; INC LR4 1;;
BNE LR6 LR14 gate;;
# Pack the scalar gates into a single vector.
SET LR4 LR3; SET LR6 CR0;;
MULT.VE LR12 CR0 0 LR0 {{ full }} CR11.L; ACC.ADD.FIRST;;
pack:
LD.MULT R0 LR4 CR6;;
MULT.EE LR0 CR1 0 LR0 {{ full }} CR9.L; AGG.SUM LR6 CR12.H;;
INC LR4 1; INC LR6 1;;
BNE LR6 LR14 pack;;
INC LR4 1; ACTIVATE.QUANTIZE identity CR12.L CR9.L CR6 LR4;;
LD.MULT R0 LR4 CR6;;
SET LR6 CR0; SET LR7 CR0; SET LR8 CR0;;
clear_output:
MULT.VE LR12 CR0 0 LR0 {{ full }} CR11.L; ACC.ADD.FIRST;;
output:
LD.MULT.CYCLIC LR6 CR3 LR0;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} CR9.L; AGG.SUM LR7 CR12.L;;
INC LR6 1; INC LR7 1;;
BEQ LR6 LR15 last;;
BEQ LR7 LR12 store;;
BEQ LR0 CR0 output;;
store:
ACTIVATE.QUANTIZE {{ output_act }} {{ full }} CR10.L CR4 LR8;;
INC LR8 1; SET LR7 CR0; BEQ LR0 CR0 clear_output;;
last:
ACTIVATE.QUANTIZE {{ output_act }} CR13.H CR10.L CR4 LR8; HALT;;
