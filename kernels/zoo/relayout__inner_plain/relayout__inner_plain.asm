{# Traverse output channels, batches, then the contiguous input plane rows. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
{% macro batch_body(tag) %}
{% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
    SET LR1 LR3 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
copy_{{tag}}:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if in0_d3 <= 128 else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.rows}} copy_{{tag}} ;;
{% else %}
    SET LR1 LR3 ; SET LR5 CR0 ;;
pixel_{{tag}}:
    SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
chunk_{{tag}}:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.chunks}} chunk_{{tag}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{cr.pixels}} pixel_{{tag}} ;;
{% endif %}
{% endmacro %}
channel:
    SET LR9 CR0 ; SET LR3 LR8 ;;
{% if in0_d0 <= 32 %}
{% for b in range(in0_d0) %}
    {{ batch_body(b) }}
{% if not loop.last %}    ADD LR3 LR3 {{cr.batchstep}} ;;{% endif %}
{% endfor %}
{% else %}
batch:
    {{ batch_body('loop') }}
    ADD LR3 LR3 {{cr.batchstep}} ; INC LR9 1 ; BLT.S LR9 {{cr.batches}} batch ;;
{% endif %}
    ADD LR8 LR8 {{cr.plane}} ; INC LR10 1 ; BLT.S LR10 {{cr.channels}} channel ;;
    HALT ;;
