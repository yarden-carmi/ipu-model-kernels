{% macro mac(prefetch, branch='') %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro chunk(count, label, looped=true) %}
 LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
{% if count == 128 %}
{% for group in range(4) %}
{% for i in range(31) %}
 {{ mac(true) }}
{% endfor %}
{% if group < 3 %}{{ mac(true) }}{% endif %}
{% endfor %}
 {{ mac(false, ' ; DEC LR7 1 ; BNE LR7 CR1 full_chunk' if looped else '') }}
{% elif count > 1 %}
{{ label }}_lane:
 {{ mac(true, ' ; BLT.S LR3 ' ~ cr.last_tail ~ ' ' ~ label ~ '_lane') }}
 {{ mac(false) }}
{% else %}
 {{ mac(false) }}
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR11 CR0 ;;
 SET LR12 {{ cr.batch_count }} ;;
batch:
 SET LR6 {{ cr.minusone }} ;;
 SET LR10 {{ cr.n }} ;;
channel:
 SET LR8 CR0 ; SET LR9 {{ cr.width }} ;;
tile:
 ADD LR2 LR8 LR11 ; SET LR4 LR6 ;;
 SUB LR2 LR2 {{ cr.width }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 {{ cr.chunks }} ;;
{% if k >= 128 %}
{% if k // 128 == 2 %}
{% for i in range(2) %}
 {{ chunk(128, 'full', false) }}
{% endfor %}
{% else %}
full_chunk:
 {{ chunk(128, 'full') }}
{% endif %}
{% endif %}
{% if k % 128 %}
 {{ chunk(k % 128, 'partial') }}
{% endif %}
 BEQ LR9 CR1 last_store ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR9 1 ;;
 INC LR8 1 ; B tile ;;
last_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
last_tile:
 SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
 ADD LR11 LR11 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
 HALT ;;
