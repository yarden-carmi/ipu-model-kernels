{% set full = cr.tail ~ '.H' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set chunks = (s0_k + 127) // 128 %}
{# kept isa:scratch-roundtrip: RMS normalization needs the stored rows for its
   reduction and its final pass; the rsqrt Newton correction keeps residual
   components in scratch to retain accuracy in the 8-bit internal format. #}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
SET LR0 CR0 ; DEC LR11 1 ;;
row:
SET LR4 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
DEC LR4 1 ;;
tile:
SET LR2 LR8 ; SET LR3 CR0 ;;
MULT.EE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - j * 128] | min %}
LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if count > 1 %}
SET LR6 CR0 ; DEC LR3 1 ;;
{% if count > 3 %}INC LR6 {{ count - 3 }} ;;{% elif count == 2 %}DEC LR6 1 ;;{% endif %}
lane_{{ j }}:
MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR6 lane_{{ j }} ;;
{% endif %}
MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1{% if count > 1 %} ; INC LR3 1{% endif %}{% if loop.last %} ; LD.MULT R0 LR10 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR7 1 ;;
SET LR5 LR7 ; SET LR6 CR0 ;;
INC LR5 7 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
INC LR6 {{ tiles }} ; INC LR10 1 ; SET LR3 CR0 ;;
BLT.S LR7 LR6 tile ; SET LR5 CR0 ;;
INC LR3 128 ;;
ADD LR9 LR3 LR3 ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
INC LR5 8 ;;
{% for i in range(tiles) %}
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ cr.tail ~ '.L' if loop.last else full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.tail ~ '.L' if loop.last else full }} ; INC LR5 1 ;;
{% endfor %}
SET LR0 CR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR5 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
INC LR5 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
DEC LR5 2 ; LD.MULT R0 LR12 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR12 CR0 ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR9 ; SET LR7 CR0 ;;
{% for i in range(tiles) %}
SET LR5 CR0 ;;
INC LR5 {{ 8 + i }} ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR5 CR0 ;;
INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR5 1 ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; SET LR5 LR7 ;;
INC LR5 {{ tiles }} ; LD.MULT R0 LR5 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endfor %}
SET LR8 LR2 ; BLT.S LR11 LR13 row ;;
HALT ;;
