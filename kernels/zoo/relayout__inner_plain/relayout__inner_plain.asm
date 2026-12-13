    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; DEC LR2 1 ;;
channel:
    SET LR9 CR0 ; SET LR11 LR10 ;;
batch:
    SET LR1 LR11 ; SET LR12 CR0 ;;
{% if in0_d3 <= 128 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
row_fast:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR12 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR12 {{cr.height}} row_fast ;;
{% else %}
row:
{% if in0_d3 // 128 %}
    SET LR13 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
full:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR13 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR13 {{cr.chunks}} full ;;
{% endif %}
{% if in0_d3 % 128 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endif %}
    INC LR12 1 ; BLT.S LR12 {{cr.height}} row ;;
{% endif %}
    ADD LR11 LR11 {{cr.batchstride}} ; INC LR9 1 ; BLT.S LR9 {{cr.batches}} batch ;;
    ADD LR10 LR10 {{cr.planestride}} ; INC LR8 1 ; BLT.S LR8 {{cr.channels}} channel ;;
    HALT ;;
