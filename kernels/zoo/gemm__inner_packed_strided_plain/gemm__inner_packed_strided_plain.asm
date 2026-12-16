{# Step 1 (store path only): write every out0 row once, so the row loop and its bound run. The arithmetic
   (gemm, +in1, RMSNorm) is not written yet. #}
    SET LR8 CR0 ; SET LR9 LR15 ;;
    ADD LR9 LR9 LR15 ;;
store:
    ACTIVATE.QUANTIZE identity {{ cr.transpose_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 store ;;
    HALT ;;
