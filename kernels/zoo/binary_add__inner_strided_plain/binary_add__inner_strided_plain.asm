# out0[p] = cat(in2[p] (1023 rows), in0[p] + in1[p]) per plane p (6 planes of 128-lane rows).
# LR1 = in2 row pointer (loads one ahead), LR4 = out0 row pointer (stored post-increment),
# LR5 = copy limit (base + lim), LR2 = plane index (in0/in1 row).
init:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 {{ cr.lim }} ; DEC LR4 1 ;;
plane:
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 LR5 copy ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR2 1 ; ADD LR5 LR5 {{ cr.rowsp }} ; BLT.S LR2 {{ cr.planes_m1 }} plane ;;
    HALT ;;
