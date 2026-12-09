{% macro mac(prefetch, branch='') %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }}{% endif %}{{ branch }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 DEC LR5 1 ; DEC LR6 1 ; SET LR10 LR15 ;;
channel:
 SET LR8 CR0 ; SET LR11 {{ cr.groups }} ;;
group:
 SET LR9 {{ cr.group_rows }} ;;
 BNE LR11 CR1 tile ;;
 SET LR9 {{ cr.last_rows }} ;;
tile:
 SUB LR2 LR8 {{ cr.width }} ; SET LR4 LR6 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 LR1 ;;
{% if k >= 128 %}
full_chunk:
 LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 LR13 ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
{% for i in range(32) %}
 {{ mac(true) }}{{ mac(true) }}{{ mac(true) }}{% if i < 31 %}{{ mac(true) }}{% else %}{{ mac(false, ' ; DEC LR7 1 ; BNE LR7 CR1 full_chunk') }}{% endif %}
{% endfor %}
{% endif %}
{% if k % 128 %}
 LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 LR13 ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
{% if k % 128 > 1 %}
partial_lane:
 {{ mac(true, ' ; BLT.S LR3 LR12 partial_lane') }}
{% endif %}
 {{ mac(false) }}
{% endif %}
 DEC LR9 1 ; BNE LR9 CR1 full_store ;;
 BNE LR11 CR1 group_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B group_end ;;
group_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B group_end ;;
full_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; B tile ;;
group_end:
 DEC LR11 1 ; BEQ LR11 CR1 channel_end ;;
 INC LR8 1 ; B group ;;
channel_end:
 SET LR6 LR4 ; SET LR9 LR14 ; BEQ LR14 CR0 next_channel ;;
pad_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR9 1 ; BNE LR9 CR1 pad_store ;;
next_channel:
 DEC LR10 1 ; BNE LR10 CR1 channel ;;
 HALT ;;
