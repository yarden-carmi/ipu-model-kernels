{#- binary add with a row operand. in0 is packed 2 per plane run (the plane's d3/128 rows of 128 are read, the pad rows
    skipped); in1 and out0 are dense: row q of a plane holds items 128q..128q+127. Loop: plane (d0*d1) x group (d3/128). -#}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR4 1 ; SET LR5 CR0 ;;
loop_a:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_group }} loop_a ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.skip }} ; SET LR3 CR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_plane }} loop_a ;;
    HALT ;;
