{% if in0_d0 == 1 and in0_d2 == 1 and in0_d3 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR4 1 ;;
gather_channel:
    MULT.EE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR1 1 ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunk_limit }} store_channel_full ;;
    BLT.S LR1 LR14 load_channel ;;
    B channel_end ;;
load_channel:
    LD.MULT R0 LR1 {{ cr.in0 }} ; B gather_channel ;;
store_channel_full:
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    BLT.S LR1 LR14 load_channel ;;
channel_end:
{% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.channel_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
{% if ((out0_d1 * 4 + 127) // 128) - ((out0_d1 + 127) // 128) > 0 %}
    SET LR3 CR0 ;;
zero_padding:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR7 zero_padding ;;
{% endif %}
    HALT ;;
{% else %}
{% macro pixel(tag) %}
{% if in0_d1 == 1 %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
    INC LR5 1 ;;
{% else %}
    SET LR1 LR8 ; SET LR6 CR0 ;;
pixel_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ; INC LR6 1 ;;
    BEQ LR3 {{ cr.chunk_limit }} full_{{ tag }} ;;
    ADD LR1 LR1 {{ cr.plane_stride }} ; BLT.S LR6 LR14 pixel_{{ tag }} ;;
    B done_{{ tag }} ;;
full_{{ tag }}:
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; ADD LR1 LR1 {{ cr.plane_stride }} ; BLT.S LR6 LR14 pixel_{{ tag }} ;;
done_{{ tag }}:
    INC LR5 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR13 CR0 ;;
batch:
    SET LR11 CR0 ;;
height:
    SET LR10 CR0 ; SET LR5 CR0 ;;
{% if in0_d3 // 4 > 0 %}
group:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 {% if in0_d1 == 1 %}; LD.MULT R0 LR8 {{ cr.in0 }}{% endif %} ;;
{% for i in range(4) %}{{ pixel('main' ~ i) }}{% endfor %}
{% if (in0_d1 * 4) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.channel_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endif %}
    BNE LR5 {{ cr.chunk_limit }} no_wrap ;;
    SET LR5 CR0 ; INC LR8 1 ;;
no_wrap:
    INC LR10 1 ; BLT.S LR10 {{ cr.width_limit }} group ;;
{% endif %}
{% if in0_d3 % 4 %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 {% if in0_d1 == 1 %}; LD.MULT R0 LR8 {{ cr.in0 }}{% endif %} ;;
{% for i in range(in0_d3 % 4) %}{{ pixel('last' ~ i) }}{% endfor %}
{% if (in0_d1 * (in0_d3 % 4)) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.last_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endif %}
{% if ((in0_d1 * 4 + 127) // 128) > ((in0_d1 * (in0_d3 % 4) + 127) // 128) %}
    SET LR12 CR0 ;;
last_zero:
    ACTIVATE.QUANTIZE identity {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR12 1 ; BLT.S LR12 LR7 last_zero ;;
{% endif %}
{% endif %}
{% if in0_d3 % 128 %}
    INC LR8 1 ;;
{% endif %}
    INC LR11 1 ; BLT.S LR11 {{ cr.height_limit }} height ;;
    ADD LR8 LR8 LR15 ; INC LR13 1 ; BLT.S LR13 {{ cr.planes }} batch ;;
    HALT ;;
{% endif %}
