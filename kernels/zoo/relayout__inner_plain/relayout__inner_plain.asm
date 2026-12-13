{# Gather each channel into the packed height slots of an output row. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
batch:
    SET LR10 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
width_loop:
    ADD LR8 LR11 LR14 ; SET LR9 CR0 ; SET LR12 CR0 ;;
group:
{% if in0_d1 % 32 == 0 and in0_d1 <= 128 and in0_d2 % 4 == 0 %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for slot in range(4) %}
    SET LR3 LR8 ; SET LR7 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
fast_channel_{{slot}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.plane}} ; INC LR5 1 ; INC LR7 1 ; LD.MULT R0 LR3 {{cr.in0}} ; BLT.S LR7 {{cr.heights}} fast_channel_{{slot}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; ADD LR8 LR8 {{cr.widthrows}} ;;
{% if ((slot + 1) * in0_d1) % 128 == 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR5 CR0 ;
{% for slot in range(4) %}
    SET LR3 LR8 ; SET LR7 CR0 ;;
channel_{{slot}}:
{% if in0_d2 % 4 and slot >= in0_d2 % 4 %}
    BEQ LR9 {{cr.groups}} zero_{{slot}} ;;
{% endif %}
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
{% if in0_d2 % 4 and slot >= in0_d2 % 4 %}
    BEQ CR0 CR0 next_{{slot}} ;;
zero_{{slot}}:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
next_{{slot}}:
{% endif %}
    INC LR5 1 ; ADD LR3 LR3 {{cr.plane}} ;;
    BLT.S LR5 LR1 no_store_{{slot}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
no_store_{{slot}}:
    INC LR7 1 ; BLT.S LR7 {{cr.channels}} channel_{{slot}} ;;
    ADD LR8 LR8 {{cr.widthrows}} ;;
{% endfor %}
{% if (4 * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
    INC LR6 1 ; INC LR10 1 ;;
    BLT.S LR6 LR1 lane_ok ;;
    SET LR6 CR0 ; INC LR14 1 ;;
lane_ok:
    BLT.S LR10 {{cr.width}} width_loop ;;
    ADD LR11 LR11 {{cr.batchstep}} ; INC LR13 1 ; BLT.S LR13 LR15 batch ;;
    HALT ;;
