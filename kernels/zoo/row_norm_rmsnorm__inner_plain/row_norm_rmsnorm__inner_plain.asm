{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_weight ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.H' %}
{% set k = (channels + 127) // 128 %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; SET LR4 CR0 ;;
INC LR4 1 ;;
row_loop:
SET LR5 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
{% for i in range(k) %}
LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; SET LR8 CR0 ;;
INC LR8 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR9 LR3 ;;
ADD LR9 LR9 LR3 ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
DEC LR8 2 ;;
SET LR14 CR1 ; LD.MULT R0 LR14 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
SET LR14 CR1 ; LD.MULT R0 LR14 {{ cr.epsilon }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR5 LR2 ; SET LR7 CR0 ;;
{% for i in range(k) %}
LD.MULT R0 LR5 {{ cr.in0 }} ;;
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR8 LR7 ;;
INC LR8 {{ k }} ;;
LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR5 ; INC LR7 1 ;;
LD.MULT R0 LR5 {{ cr.normalized }} ; ADD LR8 LR5 {{ cr.M }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR8 ;;
LD.MULT R0 LR8 {{ cr.normalized }} ;;
ADD LR8 LR8 {{ cr.M }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.normalized }} LR8 ;;
INC LR5 1 ;;
{% endfor %}
SET LR2 LR5 ;;
BLT.S LR2 {{ cr.M }} row_loop ;;
{# Transpose the two residual planes into the required row-lane layout. #}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ;;
SET LR4 CR0 ; SET LR5 CR0 ;;
SET LR15 CR0 ;;
SET LR12 CR0 ;; INC LR12 {{ k }} ;;
{% for i in range(channels // 128) %}INC LR4 128 ;;{% endfor %}
{% if channels % 128 %}INC LR4 {{ channels % 128 }} ;;{% endif %}
INC LR15 {{ [128, out0_d1] | min }} ;;
transpose_channel:
{% if out0_d1 == 1 and out0_d0 == 1 %}
LD.MULT R0 LR1 {{ cr.normalized }} ; ADD LR11 LR1 {{ cr.M }} ;;
MULT.EE LR2 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ; LD.MULT R0 LR11 {{ cr.normalized }} ;;
ADD LR11 LR11 {{ cr.M }} ;;
MULT.EE LR2 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.tail }}.L ; LD.MULT R0 LR11 {{ cr.normalized }} ;;
MULT.EE LR2 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ cr.tail }}.L ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
INC LR3 1 ;;
{% else %}
SET LR6 LR1 ; SET LR7 CR0 ;;
transpose_tile:
SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 LR6 ;;
transpose_gather:
LD.MULT R0 LR10 {{ cr.normalized }} ; ADD LR11 LR10 {{ cr.M }} ;;
MULT.EE LR2 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.tail }}.L ; LD.MULT R0 LR11 {{ cr.normalized }} ;;
MULT.EE LR2 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.tail }}.L ; ADD LR11 LR11 {{ cr.M }} ;;
LD.MULT R0 LR11 {{ cr.normalized }} ;;
MULT.EE LR2 {{ cr.final_scale }} 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR8 {{ cr.tail }}.L ; ADD LR10 LR10 LR12 ; INC LR9 1 ;;
INC LR8 1 ;;
BLT.S LR9 LR15 transpose_gather ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.{{ 'L' if out0_d1 == 1 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
INC LR3 1 ; SET LR6 LR10 ; ADD LR11 LR1 {{ cr.M }} ;;
BLT.S LR6 LR11 transpose_tile ;;
{% endif %}
INC LR2 1 ; INC LR5 1 ; SET LR9 CR0 ;;
INC LR9 128 ;;
BNE LR2 LR9 transpose_no_wrap ;;
SET LR2 CR0 ; INC LR1 1 ;;
transpose_no_wrap:
BLT.S LR5 LR4 transpose_channel ;;
HALT ;;
