{% set f = cr.full ~ '.L' %}
 SET LR0 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
batch:
 SET LR12 {{ cr.n }} ; SET LR11 CR0 ; SET LR8 CR0 ;;
channel:
 SET LR10 {{ cr.tiles }} ; SET LR9 LR14 ;;
tile:
 SET LR7 CR0 ;; INC LR7 128 ;
 {% if in0_d1 % 128 %} BEQ LR10 CR1 last_tile ;; B tile_ready ;;
last_tile:
 SET LR7 CR0 ;; INC LR7 {{ (in0_d1 - 1) % 128 + 1 }} ;;
tile_ready:
 {% else %} ;;
 {% endif %}
 SET LR6 LR9 ; SET LR5 CR0 ;;
row:
 SET LR4 LR11 ; SET LR3 LR6 ; SET LR2 {{ cr.width }} ;;
 {% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
 {% for j in range((k + 127) // 128) %}
 LD.MULT R0 LR4 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR5 {{ cr.ds_pair if loop.last else cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR4 1{% endif %} ;;
 {% endfor %}
 {% else %}
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;; LD.MULT R0 LR4 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.ds_pair if k <= 128 else cr.full }}.L ; INC LR3 1 ; INC LR4 1 ; DEC LR2 1 ;;
 {% if k > 128 %}
chunks:
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;; LD.MULT R0 LR4 {{ cr.w }} ;;
 {% if k % 128 %} BEQ LR2 CR1 last_chunk ;;
 {% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ f }} ; INC LR3 1 ; INC LR4 1 ; DEC LR2 1 ; BNE LR2 CR1 chunks ;;
 {% if k % 128 %} B dot_done ;;
last_chunk:
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.ds_pair }}.L ;;
dot_done:
 {% endif %}{% endif %}
 {% endif %}
 LD.MULT R0 LR8 {{ cr.b }} ;;
 MULT.EE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; ADD LR6 LR6 {{ cr.width }} ; DEC LR7 1 ; BNE LR7 CR1 more_row ;;
 {% if in0_d1 % 128 %} BEQ LR10 CR1 store_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; B stored ;;
 {% if in0_d1 % 128 %}store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 {% endif %}stored:
 ADD LR9 LR9 {{ cr.tilepitch }} ; DEC LR10 1 ;;
 INC LR13 1 ; BNE LR10 CR0 tile ;;
 ADD LR11 LR11 {{ cr.width }} ; INC LR8 1 ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
 ADD LR14 LR14 {{ cr.batchpitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
 HALT ;;
more_row:
 INC LR5 1 ; B row ;;
