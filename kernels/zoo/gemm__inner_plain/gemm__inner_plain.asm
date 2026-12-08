{% macro mac(last=false) %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1{% if last %} ; DEC LR7 1 ; BNE LR7 CR1 chunk{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR11 CR0 ;;
 SET LR12 {{ cr.batch_count }} ;;
batch:
 SET LR8 LR11 ; SET LR13 {{ cr.rows }} ;;
row:
 SET LR6 {{ cr.minusone }} ; SET LR10 {{ cr.blocks }} ;;
block:
 SET LR2 LR8 ; SET LR4 LR6 ;;
 DEC LR2 1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR7 CR0 ;;
{% if k >= 128 and k // 128 <= 3 %}
{% for c in range(k // 128) %}
 LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 {{ cr.minusone }} ;;
{% for i in range(32) %}
 {{ mac() }}{{ mac() }}{{ mac() }}{{ mac() }}
{% endfor %}
{% endfor %}
{% elif k >= 128 %}
{% set unroll = 3 if (k // 128) % 3 == 0 else (2 if (k // 128) % 2 == 0 else 1) %}
 INC LR7 {{ (k // 128) // unroll }} ;;
chunk:
{% for c in range(unroll) %}
 LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 {{ cr.minusone }} ;;
{% for i in range(32) %}
 {{ mac() }}{{ mac() }}{{ mac() }}{{ mac(i == 31 and loop.last and c == unroll - 1) }}
{% endfor %}
{% endfor %}
{% endif %}
{% if k % 128 %}
 LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 {{ cr.minusone }} ;;
{% if k % 128 <= 32 %}
{% for i in range(k % 128) %}{{ mac() }}{% endfor %}
{% else %}
 SET LR7 CR0 ; INC LR7 {{ k % 128 }} ;;
partial:
 {{ mac() }}
 DEC LR7 1 ; BNE LR7 CR1 partial ;;
{% endif %}
{% endif %}
 BEQ LR10 CR1 store_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR4 1 ; DEC LR10 1 ;;
 SET LR6 LR4 ; B block ;;
store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 ADD LR8 LR8 {{ cr.width }} ; DEC LR13 1 ; BNE LR13 CR1 row ;;
 ADD LR11 LR11 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
 HALT ;;
