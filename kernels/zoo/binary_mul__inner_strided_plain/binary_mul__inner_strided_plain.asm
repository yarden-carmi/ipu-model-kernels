# out[h, :] = in0_head[h, :] * in1[:]   in0 is stored as rows of 128 lanes; a row holds P = 128 // inner heads of `inner` lanes
# (head h = stored row h // P, lane offset (h % P) * inner). Each stored row is loaded once into R_CYCLIC slot 0;
# head k of the row is read at rc = k * inner (a shifted read). Output head h keeps `inner` lanes, the rest 0 (store ds).
# LR1 = stored in0 row, LR2 = out row (store reads it after its own INC: starts at -1), LR4 = row counter,
# LR5 = head counter in a row, LR14 = rc offset of the head (starts at -inner: read after its own ADD), LR15 = 0.
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SUB LR2 LR2 {{ cr.one }} ; SET LR4 {{ cr.lastr }} ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    NOP ;;
rloop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR15 ; SUB LR14 LR15 {{ cr.inner }} ; SET LR5 CR0 ;;
    NOP ;;
kloop:
    MULT.RC.VV LR14 R0 0 LR15 {{ cr.ds_in }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_in }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR14 LR14 {{ cr.inner }} ; INC LR2 1 ; INC LR5 1 ; BNE LR5 {{ cr.pm1 }} kloop ;;
    INC LR1 1 ; DEC LR4 1 ; BNE LR4 CR0 rloop ;;
    HALT ;;
