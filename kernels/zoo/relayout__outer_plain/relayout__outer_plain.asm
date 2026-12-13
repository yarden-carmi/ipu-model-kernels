{# Traverse output rows, gathering input rows with the transposed spatial stride. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR11 CR0 ;;
batch:
    SET LR12 LR11 ; SET LR8 CR0 ;;
height:
{% if in0_d1 <= 128 %}
    SET LR1 LR12 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
width_fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR1 LR1 {{cr.plane}} ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 {{cr.width}} width_fast ;;
{% else %}
    SET LR1 LR12 ; SET LR9 CR0 ;;
width:
{% if in0_d1 > 128 %}
    SET LR3 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.chunkend}} chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    ADD LR1 LR1 {{cr.skip}} ;;
    INC LR9 1 ; BLT.S LR9 {{cr.width}} width ;;
{% endif %}
    ADD LR12 LR12 {{cr.chunks}} ; INC LR8 1 ; BLT.S LR8 {{cr.height}} height ;;
    ADD LR11 LR11 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
