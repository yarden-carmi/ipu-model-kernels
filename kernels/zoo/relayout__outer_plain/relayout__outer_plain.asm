{# Copy complete channel rows, visiting spatial coordinates in output order. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ;;
width:
    SET LR1 LR9 ; SET LR12 CR0 ;;
height:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if in0_d1 > 128 %}
chunk:
    # Store must follow its multiply: a same-word store sees the new accumulator.
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{lr.chunk_limit}} chunk ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{cr.height_step}} ; INC LR12 1 ; BLT.S LR12 {{lr.height_limit}} height ;;
    ADD LR9 LR9 {{cr.chunks}} ; INC LR11 1 ; BLT.S LR11 {{lr.width_limit}} width ;;
    ADD LR9 LR9 {{cr.batch_step}} ; INC LR10 1 ; BLT.S LR10 {{lr.batch_limit}} batch ;;
    HALT ;;
