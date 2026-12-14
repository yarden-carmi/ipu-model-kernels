{# Traverse output rows in N,W,H order and gather the corresponding input rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
n_loop:
    SET LR4 CR0 ;;
w_loop:
    SET LR5 CR0 ; SET LR7 LR1 ;;
    DEC LR7 1 ;;
h_loop:
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ; INC LR7 1 ;;
{% if (in0_d1 + 127) // 128 > 1 %}
    SET LR6 CR0 ;;
chunk_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ; INC LR7 1 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{lr.chunk_limit}} chunk_loop ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR7 LR7 {{lr.row_skip}} ; INC LR5 1 ; BLT.S LR5 {{lr.height_limit}} h_loop ;;
    ADD LR1 LR1 {{cr.chunks}} ; INC LR4 1 ; BLT.S LR4 {{lr.width_limit}} w_loop ;;
    ADD LR1 LR1 {{lr.batch_skip}} ; INC LR3 1 ; BLT.S LR3 {{lr.batch_limit}} n_loop ;;
    HALT ;;
