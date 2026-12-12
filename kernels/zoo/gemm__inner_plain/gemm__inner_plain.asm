{% set chunks = (s0_k + 127) // 128 %}
{% set tiles = (s0_n + 127) // 128 %}
SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
DEC LR5 1 ; DEC LR7 1 ; INC LR9 125 ;;
INC LR10 {{ (s0_k - 1) % 128 + 1 }} ; SET LR12 CR0 ;;
DEC LR10 3 ; DEC LR12 1 ; SET LR13 CR0 ;;
INC LR13 127 ; SET LR8 {{ lr.batch_rows }} ;;
row:
SET LR4 CR0 ; SET LR11 CR0 ;;
INC LR11 {{ tiles }} ;;
tile:
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR5 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'LR12' if count > 1 else 'CR0' }} ;;
{% if count > 1 %}
lane_{{ j }}:
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} lane_{{ j }} ;;
{% endif %}
{% if count != 128 %}SET LR3 CR0 ;; INC LR3 {{ count - 1 }} ;;{% endif %}
MULT.RC.VE LR0 {{ 'LR13' if count == 128 else 'LR3' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if not loop.last %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% else %} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }}{% endif %} ;;
{% if loop.last %}MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR7 ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;{% endif %}
{% endfor %}
SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% for i in range(5) %}
{% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
SET LR5 CR0 ; SET LR6 {{ lr.batch_rows }} ; SET LR7 CR0 ;;
DEC LR7 1 ;;
{% if s2_rows > 1 %}norm_row:{% endif %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 LR5 ;;
MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{% for i in range(tiles) %}
LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.tail if loop.last else cr.full }}.L {{ cr.scratch_qf }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR1 {{ cr.tail if loop.last else cr.full }}.L ; INC LR2 1 ;;
{% endfor %}
SET LR3 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.work }} LR3 ;;
SET LR4 {{ cr.const_offset }} ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
LD.MULT R0 LR3 {{ cr.work }} ; INC LR4 1 ;;
MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.w }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.work }} LR3 ;;
SET LR3 CR0 ;;
{% for i in range(tiles) %}
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR3 {{ cr.work }} ;;
MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.work }} LR3 ;;
LD.MULT.CYCLIC LR3 {{ cr.work }} LR0 ; SET LR4 CR0 ;; INC LR4 {{ i }} ; LD.MULT R0 LR4 {{ cr.weight }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR5 1 ;;
{% if not loop.last %}SET LR3 CR0 ;;{% endif %}
{% endfor %}
{% if s2_rows > 1 %}DEC LR6 1 ; BNE LR6 CR1 norm_row ;;{% endif %}
HALT ;;
