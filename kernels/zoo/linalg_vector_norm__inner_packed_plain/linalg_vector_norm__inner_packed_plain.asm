{% macro load_lut(table) %}
 SET LR10 CR0 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ table }} LR10 ;;
 INC LR10 1 ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR8 CR0 ;;
site:
 SET LR6 LR1 ; SET LR7 CR0 ; SET LR11 CR0 ;;
 SET LR10 CR0 ;;
 MULT.VE LR0 CR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
channel:
 LD.MULT R0 LR6 {{ cr.in0 }} ;;
 MULT.EE LR8 {{ cr.upscale }} 0 LR0 {{ cr.one_full }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one_full }}.L ;;
 ADD LR6 LR6 LR15 ; INC LR7 1 ; INC LR10 1 ;;
 BEQ LR7 LR9 channel_last ;;
 BLT.S LR10 LR14 channel ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.H {{ cr.qf_out0 }}.L {{ cr.values }} LR11 ;;
 MULT.VE LR0 CR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR11 1 ; SET LR10 CR0 ;;
 B channel ;;
channel_last:
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.H {{ cr.qf_out0 }}.L {{ cr.values }} LR11 ;;
 SET LR11 CR0 ; SET LR6 LR12 ;;
negate:
 LD.MULT R0 LR11 {{ cr.values }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.H {{ cr.qf_out0 }}.L {{ cr.values }} LR6 ;;
 INC LR11 1 ; INC LR6 1 ;;
 BLT.S LR11 LR12 negate ;;
 MULT.VE LR0 CR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; AGG.MAX.FIRST LR0 {{ cr.one_full }}.H ;;
 SET LR11 CR0 ;;
maxloop:
 LD.MULT R0 LR11 {{ cr.values }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; AGG.MAX LR0 {{ cr.one_full }}.H ;;
 INC LR11 1 ;;
 BLT.S LR11 LR6 maxloop ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
 {{ load_lut(cr.lut_reciprocal) }}
 SET LR7 CR0 ;;
 INC LR7 1 ;;
 ACTIVATE.QUANTIZE reciprocal {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 SET LR11 CR0 ; SET LR7 LR12 ;;
normloop:
 LD.MULT.CYCLIC LR11 {{ cr.values }} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.H {{ cr.qf_out0 }}.L {{ cr.values }} LR7 ;;
 INC LR11 1 ; INC LR7 1 ;;
 BLT.S LR11 LR12 normloop ;;
 SET LR11 CR0 ; SET LR7 LR12 ;;
sumloop:
 LD.MULT.CYCLIC LR7 {{ cr.values }} LR0 ;;
 BEQ LR11 CR0 normfirst ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; AGG.SUM LR0 {{ cr.one_full }}.H ;;
 B normnext ;;
normfirst:
 MULT.RC.VS LR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.one_full }}.H ;;
normnext:
 INC LR11 1 ; INC LR7 1 ;;
 BLT.S LR11 LR12 sumloop ;;
 {{ load_lut(cr.lut_rsqrt) }}
 SET LR7 CR0 ;;
 INC LR7 2 ;;
 ACTIVATE.QUANTIZE rsqrt {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 {{ load_lut(cr.lut_reciprocal) }}
 SET LR7 CR0 ;;
 INC LR7 3 ;;
 ACTIVATE.QUANTIZE reciprocal {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.downscale }} 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.correction }} 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 SET LR6 CR0 ;;
 INC LR6 4 ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
 LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.one_full }}.H {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR3 1 ; INC LR2 1 ; INC LR8 1 ;;
 BEQ LR3 {{ cr.total }} done ;;
 BLT.S LR8 LR14 lane_ok ;;
 SET LR8 CR0 ; INC LR1 1 ;;
lane_ok:
 BLT.S LR2 LR13 site ;;
 SET LR2 CR0 ; INC LR4 1 ; INC LR5 1 ;;
 BEQ LR5 {{ cr.height }} batch_end ;;
 SET LR10 CR0 ;;
 INC LR10 9 ;;
 BLT.S LR4 LR10 site ;;
 SET LR4 CR0 ;;
 BEQ LR8 CR0 site ;;
 SET LR8 CR0 ; INC LR1 1 ;;
 B site ;;
batch_end:
 SET LR4 CR0 ; SET LR5 CR0 ;;
 BEQ LR8 CR0 aligned_batch ;;
 SET LR8 CR0 ; INC LR1 1 ;;
aligned_batch:
 SET LR6 CR0 ;;
 INC LR6 1 ;;
batch_advance:
 BEQ LR6 LR9 site ;;
 ADD LR1 LR1 LR15 ; INC LR6 1 ;;
 B batch_advance ;;
 B site ;;
done:
 HALT ;;
