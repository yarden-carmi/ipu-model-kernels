 {% set chunks = (k + 127) // 128 %}
 {% macro dot_mac() %}
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L
 {%- endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
 SET LR10 {{ cr.batch }} ; SET LR11 CR0 ; SET LR13 CR0 ;;
batch:
 SET LR9 {{ cr.n }} ; SET LR8 CR0 ; SET LR13 CR0 ;;
pair:
 SET LR12 CR0 ;; INC LR12 2 ;;
channel:
 SET LR6 LR11 ; SET LR5 {{ cr.msize }} ;;
row:
 LD.MULT R0 LR13 {{ cr.b }} ;;
 MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.full }}.H ; SET LR2 LR6 ; SET LR3 LR8 ; SET LR4 {{ cr.chunks }} ;;
 {% if chunks <= 32 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% for c in range(chunks) %}
 {% if not loop.first %}INC LR3 1 ; {% endif %}LD.MULT R0 LR3 {{ cr.w }} ;;
 {{ dot_mac() }}{% if not loop.last %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
 {% endfor %}
 {% else %}
dot:
 LD.MULT R0 LR3 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
 {{ dot_mac() }} ; INC LR2 1 ; DEC LR4 1 ; BNE LR4 CR1 dot ;;
 {% endif %}
 INC LR1 1 ; ADD LR6 LR6 {{ cr.chunks }} ; DEC LR5 1 ;;
 BLT.S LR1 {{ cr.lanes }} not_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR1 CR0 ;;
 INC LR7 1 ;;
not_full:
 BNE LR5 CR0 row ;;
 ADD LR8 LR8 {{ cr.chunks }} ; INC LR13 1 ; DEC LR9 1 ;;
 BEQ LR9 CR0 end_pair ;;
 DEC LR12 1 ; BNE LR12 CR1 channel ;;
end_pair:
 BEQ LR1 CR0 empty ;;
 {% if n % 2 %}
 BEQ LR9 CR0 odd_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR1 CR0 ;;
 INC LR7 1 ;;
 B empty ;;
 {% if n % 2 %}
odd_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR1 CR0 ;;
 INC LR7 1 ;;
 {% endif %}
empty:
 BNE LR9 CR0 pair ;;
 ADD LR11 LR11 {{ cr.batch_stride }} ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
 HALT ;;
