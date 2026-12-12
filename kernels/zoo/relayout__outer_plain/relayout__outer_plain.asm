{# The producer and consumer fix different lane axes; gather height from channel-lane rows. #}
{% macro height_block(count, mask, tag) %}
    SET LR11 LR8 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    DEC LR2 1 {% if count > 32 %}; INC LR3 {{ count-2 }}{% endif %} ;;
{% if count <= 32 %}
{% for i in range(count) %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR11 LR11 {{ cr.rowstride }} ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
height_{{ tag }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR11 LR11 {{ cr.rowstride }} ; LD.MULT R0 LR11 {{ cr.in0 }}{% if count > 1 %} ; BLT.S LR2 LR3 height_{{ tag }}{% endif %} ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    SET LR8 LR11 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    DEC LR4 1 ; SET LR13 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
batch:
    SET LR14 LR10 ; SET LR12 CR0 ;;
width:
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR15 LR14 ;;
channel:
    SET LR8 LR15 ;;
{% if in0_d2 // 128 > 0 %}
    SET LR9 CR0 ;;
full_height:
    {{ height_block(128, cr.full_ds, 'full') }}
    INC LR9 1 ; BLT.S LR9 {{ cr.heightgroups }} full_height ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ height_block(in0_d2 % 128, cr.tail, 'tail') }}
{% endif %}
    INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.chlimit }} channel_check ;;
    B next_width ;;
channel_check:
    BLT.S LR5 LR7 channel ;;
    SET LR5 CR0 ; INC LR15 1 ; B channel ;;
next_width:
    ADD LR14 LR14 {{ cr.widthstride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.widthlimit }} width ;;
    ADD LR10 LR10 {{ cr.batchstride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batchlimit }} batch ;;
    HALT ;;
