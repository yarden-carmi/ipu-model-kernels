// Separate sign magnitudes before quantization to preserve small negative values.
SET LR10 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
INC LR10 128 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
SET LR0 CR0 ; SET LR5 CR0 ; SET LR3 CR0 ;;
MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; DEC LR12 1 ;;
LD.MULT R1 LR0 {{ cr.work }} ; DEC LR5 1 ;;
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
loop:
MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
MULT.EE LR10 {{ cr.neg_hi_scaled }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
MULT.EE LR10 {{ cr.lower_scaled }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ; BEQ LR9 LR3 lastvalid ;;
BLT.S LR9 LR3 padding ;;
MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; INC LR5 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BLT.S LR2 LR12 loop ;;
HALT ;;
lastvalid:
MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; INC LR5 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BEQ LR7 LR9 reset ;;
BGE.S LR12 LR2 loop ;;
HALT ;;
padding:
MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active_full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BEQ LR7 LR3 reset ;;
INC LR3 1 ; BGE.S LR12 LR2 loop ;;
HALT ;;
reset:
SET LR3 CR0 ; BGE.S LR12 LR2 loop ;;
HALT ;;
