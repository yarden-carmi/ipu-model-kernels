{#
  out0 row r = d1 * 3 + c (pixel d1, channel chunk c): in0 and in1 rows follow the same order, so one row
  counter LR1 serves both loads and LR3 serves the store. Two words per row: the R0 product (ACC.ADD.FIRST),
  then the R1 product added and stored, with the next rows loaded one ahead. The last row is a tail, then
  the padding rows (to 256-row packs) are zeros.
#}
    SET LR1 CR0 ; SET LR2 {{ cr.lane }} ; SET LR3 {{ cr.minus_one }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R1 LR1 {{ cr.in1 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.limit }} loop ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BLT.S LR3 {{ cr.plimit }} pad ;;
    HALT ;;
