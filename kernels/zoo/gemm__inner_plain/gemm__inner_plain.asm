{% macro setnum(reg, value) %}
 SET {{ reg }} CR0 ;;
 {% for i in range(0, value, 255) %}INC {{ reg }} {{ [255, value-i] | min }} ;;{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
 SET LR11 CR0 ; DEC LR10 1 ;;
 INC LR11 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
 {{ setnum('LR15', in0_d0) }}
batch:
 SET LR13 CR0 ; SET LR2 CR0 ;;
 INC LR2 1 ;;
channel:
 SET LR12 LR1 ; SET LR6 CR0 ;;
tile:
 SET LR5 LR2 ; LD.MULT R1 LR2 {{ cr.w }} ;;
 INC LR5 1 ;;
 MULT.RC.VE LR11 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 LR12 ; SET LR9 CR0 ;;
chunk:
 LD.MULT R0 LR5 {{ cr.w }} ; SET LR4 LR3 ; SET LR7 CR0 ;;
 {% if in0_d1 % 128 %}
 {% if in0_d1 > 128 %}
 {{ setnum('LR8', (in0_d1 - 1) // 128) }}
 BNE LR6 LR8 full_rows ;;
 {% endif %}
 {{ setnum('LR8', in0_d1 % 128 - 1) }}
 DEC LR8 1 ;;
 B rows_ready ;;
full_rows:
 {% endif %}
 {{ setnum('LR8', 126) }}
rows_ready:
 DEC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
row:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR7 1 ; ADD LR4 LR4 {{ cr.chunks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR7 LR8 row ;;
 INC LR3 1 ; INC LR5 1 ; INC LR9 1 ;;
 BLT.S LR9 {{ cr.chunks }} chunk ;;
 {% if in0_d1 % 128 and in0_d1 > 128 %}
 {{ setnum('LR8', (in0_d1 - 1) // 128) }}
 BEQ LR6 LR8 store_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B stored ;;
store_tail:
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
stored:
 INC LR6 1 ; ADD LR12 LR12 {{ cr.tile_stride }} ;;
 BLT.S LR6 {{ cr.tiles }} tile ;;
 ADD LR2 LR2 {{ cr.wstride }} ; INC LR13 1 ;;
 BLT.S LR13 {{ cr.n }} channel ;;
 ADD LR1 LR1 {{ cr.batch }} ; DEC LR15 1 ;;
 BNE LR15 CR0 batch ;;
 HALT ;;
