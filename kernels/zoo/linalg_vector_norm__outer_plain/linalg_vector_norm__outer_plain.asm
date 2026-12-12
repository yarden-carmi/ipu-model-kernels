{% for i in range(5) %}
{% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
SET LR3 CR0 ; SET LR8 CR0 ;;
chunk:
SET LR6 CR0 ; SET LR7 CR1 ;;
INC LR7 1 ;;
pixel:
SET LR4 {{ cr.pitch }} ;;
LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; DEC LR4 1 ; INC LR3 1 ;;
BEQ LR4 CR0 pixel_done ;;
blocks:
LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
DEC LR4 1 ;;
BEQ LR4 CR0 block_last ;;
block_loop:
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; DEC LR4 1 ; BNE LR4 CR1 block_loop ;;
block_last:
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR3 1 ;;
pixel_done:
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.q }}.L {{ cr.tmp }} LR0 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.q }}.L {{ cr.tmp }} LR2 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR2 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.q }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.q }}.L {{ cr.tmp }} LR7 ; INC LR6 1 ; INC LR8 1 ;;
INC LR7 1 ;;
BGE.S LR8 {{ cr.width }} finish ;;
BLT.S LR6 {{ cr.limit }} pixel ;;
finish:
SET LR7 CR1 ; SET LR5 CR0 ;;
INC LR7 1 ;;
gather:
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.q }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR7 1 ;;
INC LR5 1 ;;
BLT.S LR5 LR6 gather ;;
BGE.S LR8 {{ cr.width }} store_tail ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ;;
B chunk ;;
store_tail:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ;;
SET LR8 CR0 ; BLT.S LR1 {{ cr.total }} chunk ;;
HALT ;;
