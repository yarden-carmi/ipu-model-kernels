{# binary_add_none: element-wise in0 + in1, broadcast none. #}
{# in0/in1: lanes=2, rows=[0,1] (d2 along the 128 lanes). out0: lanes=1,
   rows=[0,2], pack=2 (two consecutive d2 elements packed into one row at
   lanes 0 and 1). Each output row holds in0[2r]+in1[2r] at lane 0 and
   in0[2r+1]+in1[2r+1] at lane 1. #}
{# Single loop over all out0 rows (= pairs). R0/R1 hold one in0/in1 row
   (128 lanes = 64 pairs); every 64 pairs the row is reloaded. Per pair:
   MULT.EE broadcasts one source element (x 1.0) and AGG.SUM places each
   into a dedicated R_ACC lane (dest lanes 0 and 1 via ds(1)); store ds(2).
   MULT.EE reads R0++R1: lane<128 -> R0, lane+128 -> R1. #}
    SET LR0 CR0 ;;                       # lane = 0
    SET LR2 {{ cr.c128 }} ;;             # LRb = 128 (R0++R1 offset for in1)
    SET LR4 CR0 ;;                       # pair counter
    SET LR5 CR0 ;;                       # in0 row pointer
    SET LR6 CR0 ;;                       # in1 row pointer
    SET LR7 CR0 ;;                       # out0 row pointer
    DEC LR7 1 ;;                         # = -1 (first store row 0)
    SET LR8 CR0 ;;                       # mask_shift = 0
    SET LR9 CR0 ;;                       # dest lane 0 (even element)
    SET LR10 CR1 ;;                      # dest lane 1 (odd element)
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR6 {{ cr.in1 }} ;;
pair:
    BGE.S LR4 {{ cr.total_pairs }} done ;;   # all out0 rows written
    BGE.S LR0 {{ cr.c128 }} reload ;;   # end of in0/in1 row -> reload next row
    MULT.EE LR0 CR1 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; ADD LR1 LR0 CR1 ;;
    MULT.EE LR1 CR1 0 LR8 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; ADD LR0 LR0 {{ cr.two }} ; ADD LR3 LR2 CR1 ;;
    MULT.EE LR2 CR1 0 LR8 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ;;
    MULT.EE LR3 CR1 0 LR8 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; ACTIVATE.QUANTIZE identity {{ cr.pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR2 LR2 {{ cr.two }} ; INC LR4 1 ; B pair ;;
reload:
    ADD LR5 LR5 CR1 ; ADD LR6 LR6 CR1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR6 {{ cr.in1 }} ;;
    SET LR0 CR0 ; SET LR2 {{ cr.c128 }} ; B pair ;;
done:
    HALT ;;
