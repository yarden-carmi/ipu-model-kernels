{# Gather channels for each spatial position from the packed input rows. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    DEC LR4 1 ; SET LR13 CR0 ; SET LR7 CR0 ;;
    INC LR7 127 ;;
batch:
    SET LR8 LR10 ; SET LR1 LR10 ; SET LR12 CR0 ;;
    SET LR14 CR0 ;;
    SET LR15 CR0 ;;
height:
    SET LR5 LR14 ; SET LR9 CR0 ; SET LR6 CR0 ;;
width:
    ADD LR11 LR8 LR9 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% if in0_d1 <= 128 %}
    SET LR3 {{ cr.chlimit }} ;;
    DEC LR3 1 ;;
channel_fast:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR11 LR11 {{ cr.stride }} ; LD.MULT R0 LR11 {{ cr.in0 }}{% if in0_d1 > 1 %} ; BLT.S LR2 LR3 channel_fast{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% else %}
{% for chunk in range((in0_d1 + 127) // 128) %}
    SET LR3 CR0 ;;
    INC LR3 {{ ((in0_d1 - chunk * 128) if in0_d1 - chunk * 128 < 128 else 128) - 1 }} ;;
    DEC LR3 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
channel_{{ chunk }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; ADD LR11 LR11 {{ cr.stride }} ; LD.MULT R0 LR11 {{ cr.in0 }}{% if in0_d1 - chunk * 128 > 1 %} ; BLT.S LR2 LR3 channel_{{ chunk }}{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail if loop.last else cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% endif %}
    INC LR5 1 ; BLT.S LR5 LR7 no_lane_carry ;;
    SET LR5 CR0 ; INC LR9 1 ;;
no_lane_carry:
    INC LR6 1 ; BLT.S LR6 {{ cr.widthlimit }} width ;;
    ADD LR14 LR14 {{ cr.widthlimit }} ;;
    INC LR14 1 ;;
    SET LR11 CR0 ;;
    INC LR11 {{ (128 // in0_d3 - 1) if in0_d3 <= 128 else 0 }} ;;
    INC LR15 1 ; BLT.S LR15 LR11 row_offset ;;
    SET LR14 CR0 ; SET LR15 CR0 ; ADD LR1 LR1 {{ cr.groupstride }} ;;
    SET LR8 LR1 ; B no_row_carry ;;
row_offset:
    BLT.S LR7 LR14 offset_carry ;;
    B no_row_carry ;;
offset_carry:
    DEC LR14 128 ; INC LR8 1 ; B row_offset ;;
no_row_carry:
    INC LR12 1 ; BLT.S LR12 {{ cr.heightlimit }} height ;;
    ADD LR10 LR10 {{ cr.batchstride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batchlimit }} batch ;;
    HALT ;;
