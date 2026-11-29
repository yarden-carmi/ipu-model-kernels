{# Unzip the odd elements of each input row. Each temporary row contains
   values from one source row only, so its quantization is lossless. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    SET LR10 {{ cr.source_rows }} ; SET LR11 {{ cr.minusone }} ;;
stage_row:
    SET LR2 LR11 ; SET LR3 LR11 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BNE LR1 CR0 stage_low ;;
    INC LR3 64 ;;
stage_low:
    MULT.EE LR15 CR0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
stage_lane:
    MULT.EE LR2 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR2 2 ; INC LR3 1 ; BLT.S LR2 {{ cr.last_lane }} stage_lane ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR0 ;;
    INC LR0 1 ; INC.MODP2 LR1 CR1 1 ; DEC LR10 1 ; BGT.S LR10 CR1 stage_row ;;

{# One output row: 128 columns from two adjacent unzipped source rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; INC LR8 64 ; INC LR9 128 ;;
    INC LR10 2 ;;
output_row:
    SET LR3 CR0 ;;
output_tile:
    ADD LR4 LR3 LR3 ; SET LR5 LR1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.temp }} LR15 ;;
    ADD LR11 LR4 CR1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.temp }} LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VE LR8 LR2 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; BLT.S LR6 {{ cr.k_last }} key_advance ;;
    B output_store ;;
key_advance:
    ADD LR4 LR4 {{ cr.source_stride }} ; ADD LR11 LR11 {{ cr.source_stride }} ; ADD LR5 LR5 {{ cr.source_stride }} ; LD.MULT.CYCLIC LR4 {{ cr.temp }} LR15 ;;
    LD.MULT.CYCLIC LR11 {{ cr.temp }} LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VE LR8 LR2 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; BLT.S LR6 {{ cr.k_last }} key_advance ;;
output_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.tiles_last }} next_tile ;;
    INC LR0 1 ; B next_row ;;
next_tile:
    INC LR0 1 ; B output_tile ;;
next_row:
    INC.MODP2 LR2 LR10 7 ; INC LR7 1 ; BLT.S LR7 {{ cr.m_last }} update_row ;;
    HALT ;;
update_row:
    BNE LR2 CR0 output_row ;;
    INC LR1 1 ; B output_row ;;
