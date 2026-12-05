{% macro load_lut(table) %}
 SET LR10 CR0 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ table }} LR10 ;;
 INC LR10 1 ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
tile:
 SET LR8 CR0 ; INC LR4 1 ;;
 BEQ LR4 {{ cr.chunks }} last_chunk ;;
 SET LR9 LR14 ;;
 B site ;;
last_chunk:
 SET LR9 LR13 ;;
site:
 SET LR6 LR1 ; SET LR7 CR0 ; SET LR11 CR0 ;;
 SET LR10 CR0 ;;
channel:
 LD.MULT R0 LR6 {{ cr.in0 }} ;;
 MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ;;
 ADD LR6 LR6 {{ cr.chunks }} ; INC LR7 1 ; INC LR10 1 ;;
 BEQ LR7 {{ cr.in0_d1 }} channel_last ;;
 BLT.S LR10 LR14 channel ;;
 ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.values }} LR11 ;;
 INC LR11 1 ; SET LR10 CR0 ;;
 B channel ;;
channel_last:
 ACTIVATE.QUANTIZE identity {{ cr.channel_tail }}.L {{ cr.qf_in0 }}.L {{ cr.values }} LR11 ;;
 SET LR11 CR0 ;;
 LD.MULT.CYCLIC LR11 {{ cr.values }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 CR15.L ;;
 INC LR11 1 ;;
 BEQ LR11 LR12 summed ;;
reduce:
 LD.MULT.CYCLIC LR11 {{ cr.values }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 CR15.L ;;
 INC LR11 1 ;;
 BLT.S LR11 LR12 reduce ;;
summed:
 {{ load_lut(cr.lut_rsqrt) }}
 ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 {{ load_lut(cr.lut_reciprocal) }}
 ACTIVATE.QUANTIZE reciprocal {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR8 1 ; INC LR3 1 ;;
 BLT.S LR8 LR9 site ;;
 INC LR2 1 ;;
 BEQ LR2 {{ cr.tiles }} done ;;
 BEQ LR4 {{ cr.chunks }} next_row ;;
 INC LR1 1 ;;
 B tile ;;
next_row:
 SET LR4 CR0 ; ADD LR5 LR5 LR15 ;;
 SET LR1 LR5 ;;
 B tile ;;
done:
 HALT ;;
