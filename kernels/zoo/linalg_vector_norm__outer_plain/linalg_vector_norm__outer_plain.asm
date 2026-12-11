SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR8 CR0 ;;
block:
SET LR7 CR0 ;;
site:
SET LR3 {{ cr.chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {% if channels <= 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {% if channels <= 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L ; INC LR1 1 ; DEC LR3 1 ;;
BEQ LR3 CR0 sum_done ;;
chunk:
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if channels % 128 %}BEQ LR3 CR1 last_chunk ;;{% endif %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR1 1 ; DEC LR3 1 ;;
BNE LR3 CR0 chunk ;;
{% if channels % 128 %}
last_chunk:
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ; INC LR1 1 ;;
{% endif %}
sum_done:
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
DEC LR6 4 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% for i in range(5) %}
{% if i %}INC LR5 1 ;{% endif %} LD.LUT {{ i }} CR0 LR5 ;;
{% endfor %}
DEC LR5 4 ; SET LR9 LR7 ;;
INC LR9 2 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE reciprocal {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR9 ;;
INC LR7 1 ; INC LR8 1 ;;
BEQ LR8 {{ cr.sites }} gather ;;
BLT.S LR7 {{ cr.lanes }} site ;;
gather:
SET LR9 CR0 ;;
gather_loop:
SET LR10 LR9 ;;
INC LR10 2 ;;
LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ;;
INC LR9 1 ;;
BLT.S LR9 LR7 gather_loop ;;
BEQ LR8 {{ cr.sites }} store_tail ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; BEQ LR0 CR0 block ;;
store_tail:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.site_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
HALT ;;
