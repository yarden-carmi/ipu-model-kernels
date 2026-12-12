{# Walk each channel's spatial plane, gathering one output row at a time. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ; SET LR13 CR0 ; SET LR12 CR0 ;;
batch:
    SET LR10 LR13 ; SET LR11 LR12 ; SET LR5 CR0 ;;
channel:
    SET LR7 LR10 ; SET LR3 LR11 ; SET LR6 CR0 ;;
height:
    SET LR9 CR0 ; SET LR15 CR0 ;;
{% if in0_d3 // 128 %}
    {% if in0_d3 // 128 > 1 %}INC LR9 {{in0_d3 // 128 - 1}} ;;{% endif %}
chunk:
    SET LR8 CR0 ;; DEC LR8 1 ;;
    SET LR14 CR0 ;; INC LR14 127 ;;
pixel:
    LD.MULT R0 LR7 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ;;
{% if in0_d1 % 128 == 0 %}
    INC LR7 {{in0_d1 // 128}} ;;
{% else %}
    INC LR15 1 ; ADD LR3 LR3 {{cr.channels}} ;;
    BLT.S LR15 {{cr.two}} normalize ;;
    SET LR15 CR0 ; ADD LR3 LR3 LR1 ;;
normalize:
    BLT.S LR3 {{cr.v128}} ready ;;
    SUB LR3 LR3 {{cr.v128}} ; INC LR7 1 ; BGE.S LR3 {{cr.v128}} normalize ;;
ready:
{% endif %}
    BLT.S LR8 LR14 pixel ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 {% if in0_d3 // 128 > 1 %}; DEC LR9 1 ; BLT.S LR0 LR9 chunk{% endif %} ;;
{% endif %}
{% if in0_d3 % 128 %}
    SET LR8 CR0 ;; DEC LR8 1 ;;
    SET LR14 CR0 ;; {% if in0_d3 % 128 > 1 %}INC LR14 {{in0_d3 % 128 - 1}} ;;{% endif %}
pixel_tail:
    LD.MULT R0 LR7 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ;;
{% if in0_d1 % 128 == 0 %}
    INC LR7 {{in0_d1 // 128}} ;;
{% else %}
    INC LR15 1 ; ADD LR3 LR3 {{cr.channels}} ;;
    BLT.S LR15 {{cr.two}} normalize_tail ;;
    SET LR15 CR0 ; ADD LR3 LR3 LR1 ;;
normalize_tail:
    BLT.S LR3 {{cr.v128}} ready_tail ;;
    SUB LR3 LR3 {{cr.v128}} ; INC LR7 1 ; BGE.S LR3 {{cr.v128}} normalize_tail ;;
ready_tail:
{% endif %}
    {% if in0_d3 % 128 > 1 %}BLT.S LR8 LR14 pixel_tail ;;{% endif %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
{% if in0_d3 % 2 %}
    ADD LR3 LR3 {{cr.channels}} ;; ADD LR3 LR3 LR1 ;;
normalize_pad:
    BLT.S LR3 {{cr.v128}} ready_pad ;;
    SUB LR3 LR3 {{cr.v128}} ; INC LR7 1 ; BGE.S LR3 {{cr.v128}} normalize_pad ;;
ready_pad:
{% endif %}
    INC LR6 1 {% if in0_d2 > 1 %}; BLT.S LR6 {{cr.height_end}} height{% endif %} ;;
    INC LR11 1 ; INC LR5 1 ;;
    BLT.S LR11 {{cr.v128}} channel_ready ;;
    SET LR11 CR0 ; INC LR10 1 ;;
channel_ready:
    {% if in0_d1 > 1 %}BLT.S LR5 {{cr.channel_end}} channel ;;{% endif %}
    ADD LR12 LR12 {{cr.batch_words}} ;;
batch_normalize:
    BLT.S LR12 {{cr.v128}} batch_ready ;;
    SUB LR12 LR12 {{cr.v128}} ; INC LR13 1 ; BGE.S LR12 {{cr.v128}} batch_normalize ;;
batch_ready:
    INC LR4 1 {% if in0_d0 > 1 %}; BLT.S LR4 {{cr.batch_end}} batch{% endif %} ;;
    HALT ;;
