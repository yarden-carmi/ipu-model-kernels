# Walk output planes, then (input y, phase y), then (input x, phase x).
# Each phase-x input row is one height stride from its predecessor.
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
plane:
SET LR3 LR2 ; SET LR4 LR14 ;;
y:
SET LR5 LR3 ; SET LR6 {{ cr.ph2 }} ;;
line:
SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
SET LR10 LR5 ;;
sample:
LD.MULT R0 LR10 {{ cr.in0 }} ;;
MULT.EE LR7 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; BEQ LR8 {{ cr.last_px }} end_x ;;
ADD LR10 LR10 {{ cr.in0_d2 }} ; INC LR8 1 ; B advance ;;
end_x:
SET LR8 CR0 ; SET LR10 LR5 ; BEQ LR7 {{ cr.last_x }} end_line ;;
INC LR7 1 ;;
advance:
BEQ LR9 {{ cr.last_lane }} full_row ;;
INC LR9 1 ; B sample ;;
full_row:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR9 CR0 ;;
INC LR1 1 ; B sample ;;
end_line:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR5 LR5 {{ cr.phase_y_step }} ; DEC LR6 1 ;;
INC LR1 1 ; BNE LR6 CR0 line ;;
INC LR3 1 ; DEC LR4 1 ;;
BNE LR4 CR0 y ;;
ADD LR2 LR2 {{ cr.plane_step }} ; DEC LR15 1 ;;
BNE LR15 CR0 plane ;;
HALT ;;
