{#- binary add with a row operand: in0 and out0 hold 4 items of d3 per row at lanes 0..3 (lane dim d2 = 1);
    operand row g holds items 4g..4g+3 at the same lanes. Loop: plane (d0*d1) x group (ceil(d3/4)). -#}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop_a:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.in1 }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.quad }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} loop_a ;;
    SET LR3 CR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_plane }} loop_a ;;
    HALT ;;
