{% if in0_d2 == 1 and in0_d3 <= 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
copy_row:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR1 {{lr.copy_rows}} copy_row ;;
    HALT ;;
{% elif in0_d2 % 2 == 0 and in0_d3 <= 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR8 CR0 ;;
pack_loop:
    SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ;;
    SET LR6 LR4 ; SET LR7 LR5 ;;
{% for i in range((in0_d3 + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
    SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ;;
    SET LR6 LR4 ; SET LR7 LR5 ;;
    ADDBI LRD6 {{in0_d3}} ;;
{% for i in range((in0_d3 + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{lr.pack_groups}} pack_loop ;;
    HALT ;;
{% else %}
{# The producer's width lanes must become the consumer's height lanes. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR3 CR0 ;;
    INC LR3 127 ;;
batch:
    SET LR12 LR11 ; SET LR9 CR0 ; SET LR6 CR0 ;;
width:
    SET LR8 LR12 ; SET LR7 CR0 ;;
channel:
    SET LR1 LR8 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% if in0_d2 <= 128 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% if in0_d2 > 1 %}
height_fast:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.chunks}} ; INC LR5 1 ; INC LR4 1 ; BLT.S LR4 {{cr.height_limit}} height_fast ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% else %}
height:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR1 LR1 {{cr.chunks}} ; INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR5 LR3 not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
not_full:
    BLT.S LR4 {{lr.height}} height ;;
{% if in0_d2 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endif %}
    ADD LR8 LR8 {{cr.plane}} ; INC LR7 1 ; BLT.S LR7 {{lr.channel_count}} channel ;;
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR3 width_continue ;;
    SET LR6 CR0 ; INC LR12 1 ;;
width_continue:
    BLT.S LR9 {{cr.width}} width ;;
    ADD LR11 LR11 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{lr.batches}} batch ;;
    HALT ;;
{% endif %}
