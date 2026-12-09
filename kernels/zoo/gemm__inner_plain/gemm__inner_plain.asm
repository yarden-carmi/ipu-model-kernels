{% macro dot() %}
 LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR2 LR8{% if (k + 127) // 128 > 32 %} ; SET LR7 {{ cr.inchunks }}{% endif %} ;;
{% if (k + 127) // 128 <= 32 %}
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 {% for chunk in range((k + 127) // 128) %}
 LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
 {% endfor %}
{% else %}
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;;
dot_chunk:
 LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; DEC LR7 1 ; BNE LR7 CR1 dot_chunk ;;
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR8 {{ cr.minusone }} ; SET LR5 {{ cr.minusone }} ;;
 SET LR9 {{ cr.rows }} ;;
row:
 SET LR4 {{ cr.minusone }} ; SET LR10 {{ cr.tiles }} ;;
tile:
 SET LR3 CR0 ; SET LR6 {{ cr.tilecount }} ;;
{% if n % 128 %}
 BNE LR10 CR1 channel ;;
 SET LR6 {{ cr.remainder }} ;;
{% endif %}
channel:
 {{ dot() }}
 INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
{% if n % 128 %}
 BEQ LR10 CR1 last_store ;;
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR1 tile ;;
{% if n % 128 %}
 B row_done ;;
last_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
row_done:
 ADD LR8 LR8 {{ cr.inchunks }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
 HALT ;;
