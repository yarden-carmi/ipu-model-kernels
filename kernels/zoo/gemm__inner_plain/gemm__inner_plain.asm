{% set f = cr.full ~ '.L' %}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
head:
 SET LR12 {{ cr.columns }} ;;
column:
 SET LR11 LR14 ; SET LR10 {{ cr.rowcount }} ; SET LR5 CR0 ;;
row:
 # Convert the flattened output position into an input row and a weight channel.
 SET LR8 LR11 ; SET LR9 CR0 ;;
divide:
 BLT.S LR8 {{ cr.n }} divided ;;
 SUB LR8 LR8 {{ cr.n }} ; ADD LR9 LR9 {{ cr.width }} ; B divide ;;
divided:
 SET LR4 CR0 ;;
 {% for bit in range(7, -1, -1) %}
 ADD LR4 LR4 LR4 ;;
 {% if (((k + 127) // 128) // (2 ** bit)) % 2 %}
 ADD LR4 LR4 LR8 ;;
 {% endif %}
 {% endfor %}
 SET LR3 LR9 ; SET LR2 {{ cr.width }} ;;
 {% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
 {% for j in range((k + 127) // 128) %}
 LD.MULT R0 LR4 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR5 {{ cr.ds_pair if loop.last else cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR4 1{% endif %} ;;
 {% endfor %}
 {% else %}
 LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;; LD.MULT R0 LR4 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR3 1 ; INC LR4 1 ; DEC LR2 1 ;;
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
 LD.MULT R0 LR8 {{ cr.b }} ;;
 MULT.EE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; ADD LR11 LR11 {{ cr.columns }} ; DEC LR10 1 ;;
 BEQ LR10 CR0 last_row ;;
 INC LR5 1 ;;
 {% if out0_d2 > 128 %}
 SET LR6 CR0 ;; INC LR6 128 ;;
 BNE LR5 LR6 row ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; SET LR5 CR0 ; B row ;;
 {% else %}
 B row ;;
 {% endif %}
last_row:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
 INC LR13 1 ; INC LR14 1 ; DEC LR12 1 ; BNE LR12 CR1 column ;;
 ADD LR14 LR14 {{ cr.headskip }} ; DEC LR15 1 ; BNE LR15 CR1 head ;;
 HALT ;;
