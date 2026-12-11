{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR7 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
SET LR11 CR0 ;;
INC LR11 128 ;;
site:
SET LR3 {{ cr.chunks }} ;
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {% if channels <= 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {% if channels <= 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L ; INC LR1 1 ; DEC LR3 1 ;;
BEQ LR3 CR0 sum_done ;;
chunk:
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if channels % 128 %}
BEQ LR3 CR1 last_chunk ;;
{% endif %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR1 1 ; DEC LR3 1 ;;
BNE LR3 CR0 chunk ;;
{% if channels % 128 %}
last_chunk:
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ; INC LR1 1 ;;
{% endif %}
sum_done:
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
SET LR4 CR1 ; ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
SET LR9 LR7 ;;
INC LR9 2 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR9 ;;
INC LR7 1 ; INC LR8 1 ; INC LR12 1 ;;
BEQ LR8 {{ cr.sites }} gather ;;
BEQ LR12 {{ cr.pack_sites }} gather ;;
BLT.S LR7 LR11 site ;;
gather:
SET LR9 CR0 ;;
gather_loop:
SET LR10 LR9 ;;
INC LR10 2 ;;
LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ;;
INC LR9 1 ;;
BLT.S LR9 LR7 gather_loop ;;
BEQ LR7 LR11 store_full ;;
BEQ LR8 {{ cr.sites }} store_last ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
BEQ CR0 CR0 stored ;;
store_last:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
BEQ CR0 CR0 stored ;;
store_full:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
INC LR2 1 ; SET LR7 CR0 ;;
BLT.S LR12 {{ cr.pack_sites }} continue_sites ;;
SET LR12 CR0 ;;
continue_sites:
BLT.S LR8 {{ cr.sites }} site ;;
SET LR13 CR0 ;;
BEQ LR13 {{ cr.pad_rows }} finished ;;
MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
pad_loop:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; INC LR13 1 ;;
BLT.S LR13 {{ cr.pad_rows }} pad_loop ;;
finished:
HALT ;;
