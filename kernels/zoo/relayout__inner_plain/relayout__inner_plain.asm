{# Visit output rows in batch, height, channel order. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ;;
height:
    SET LR1 LR9 ; SET LR12 CR0 ;;
{% if in0_d3 <= 128 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% if in0_d1 > 1 %}
channel_stream:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{cr.plane_stride}} ; INC LR12 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; BLT.S LR12 {{lr.channel_stream_limit}} channel_stream ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% else %}
channel:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; BLT.S LR3 {{lr.chunk_limit}} chunk ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ;;
    ADD LR1 LR1 {{cr.channel_step}} ; INC LR12 1 ; BLT.S LR12 {{lr.channel_limit}} channel ;;
{% endif %}
    ADD LR9 LR9 {{cr.chunks}} ; INC LR11 1 ; BLT.S LR11 {{lr.height_limit}} height ;;
    ADD LR9 LR9 {{cr.batch_step}} ; INC LR10 1 ; BLT.S LR10 {{lr.batch_limit}} batch ;;
    HALT ;;
