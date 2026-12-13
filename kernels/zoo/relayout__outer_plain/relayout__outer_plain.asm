{# Transpose between the producer's channel lanes and the consumer's width lanes. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR3 LR10 ; SET LR5 CR0 ; SET LR8 CR0 ;;
channel:
    SET LR1 LR3 ; SET LR6 CR0 ;;
{% macro chunk(tag, count, mask) %}
    SET LR9 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR9 1 ;;
{% if count > 2 %}
    SET LR11 CR0 ;; INC LR11 {{count - 3}} ;;
item_{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR9 1 ; ADD LR1 LR1 {{cr.step}} ; BLT.S LR9 LR11 item_{{tag}} ;;
{% elif count == 2 %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR9 1 ; ADD LR1 LR1 {{cr.step}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; INC LR9 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{cr.step}} ;;
{% endmacro %}
{% if in0_d2 // 128 %}
chunk_loop:
    {{chunk('full', 128, cr.full)}}
    INC LR6 1 ; BLT.S LR6 {{cr.chunks}} chunk_loop ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{chunk('tail', in0_d2 % 128, cr.tail)}}
{% endif %}
    INC LR5 1 ; INC LR8 1 ; BLT.S LR5 LR12 lane_ok ;;
    SET LR5 CR0 ; INC LR3 1 ;;
lane_ok:
    BLT.S LR8 {{cr.channels}} channel ;;
    ADD LR10 LR10 {{cr.batchstep}} ; INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
