SET LR7 CR0 ; SET LR8 {{ cr.batch }} ; SET LR11 CR0 ;;
DEC LR7 1 ; SET LR0 CR0 ;;
batch:
SET LR9 {{ cr.rows }} ; SET LR3 CR0 ; SET LR6 LR11 ;;
row:
SET LR4 CR0 ; SET LR10 CR0 ;;
DEC LR4 1 ;;
panel:
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR6 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
SET LR5 {{ cr.kcount }} ;;
dot:
LD.MULT R0 LR2 {{ cr.in0 }} ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.pitch }} ;;
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR5 1 ; BNE LR5 CR1 dot ;;
INC LR10 1 ; BEQ LR10 {{ cr.blocks }} last_panel ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B panel ;;
last_panel:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR3 1 ; DEC LR9 1 ; BEQ LR9 CR1 next_batch ;;
BLT.S LR3 LR14 row ;;
SET LR3 CR0 ; INC LR6 1 ; B row ;;
next_batch:
ADD LR11 LR11 {{ cr.batch_advance }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
HALT ;;
