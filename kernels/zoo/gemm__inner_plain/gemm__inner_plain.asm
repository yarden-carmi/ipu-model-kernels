{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set s = cr.scratch_qf ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set chunks = (s0_k + 127) // 128 %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
INC LR1 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
DEC LR10 1 ; DEC LR11 1 ;;
row:
SET LR4 CR0 ; SET LR6 CR0 ;;
DEC LR4 1 ;;
{% for t in range(tiles) %}
MULT.EE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR2 LR8 ;;
DEC LR2 1 ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - j * 128] | min %}
LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR7 CR0 ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ;;
{% if count > 1 %}
DEC LR3 1 ; INC LR7 {{ count - 2 }} ;;
lane_{{t}}_{{j}}:
MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
MULT.RC.VE LR1 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR1 ; INC LR4 1 ; BLT.S LR3 LR7 lane_{{t}}_{{j}} ;;
SET LR3 CR0 ;;
INC LR3 {{ count - 1 }} ;;
{% endif %}
MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ;;
MULT.RC.VE LR1 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; SET LR5 CR0 ;;
{% endfor %}
INC LR10 1 ; LD.MULT R0 LR10 {{ cr.in1 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR5 {{ 8+t }} ;;
ACTIVATE.QUANTIZE identity {{ cr.full ~ '.H' if loop.last else full }} {{ q }} {{ cr.tmp }} LR5 ;;
{% endfor %}
SET LR0 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ;;
SET LR5 CR0 ;;
INC LR5 8 ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
{% for i in range(tiles) %}
MULT.RC.VS LR3 0 LR0 {{ cr.full ~ '.H' if loop.last else full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full ~ '.H' if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
INC LR6 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
SET LR5 CR0 ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.scale }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ s }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
SET LR5 CR0 ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 5 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR9 ; SET LR7 CR0 ;;
{% for i in range(tiles) %}
SET LR5 CR0 ; SET LR4 CR0 ;;
INC LR5 {{ 8+i }} ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
{% for j in range(8) %}
MULT.RC.VV {{ 'LR0' if j % 2 == 0 else 'LR9' }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if j == 0 %}.FIRST{% endif %}{% if j == 3 %} ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ; SET LR6 LR7 ; LD.MULT R0 LR7 {{ cr.weight }} ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ; INC LR6 {{ tiles }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full ~ '.H' if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endfor %}
{% for j in range(chunks) %}INC LR8 1 ;;
{% endfor %}DEC LR15 1 ; BNE LR15 CR1 row ;;
HALT ;;
