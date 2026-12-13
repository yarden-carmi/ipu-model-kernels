    SET LR0 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% if in0_d1 <= 32 %}
    SET LR1 CR0 ;;
    INC LR1 127 ;;
{% endif %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR12 LR8 ;;
height:
    SET LR13 CR0 ; SET LR14 LR12 ;;
width:
    SET LR15 CR0 ; SET LR4 LR14 ;;
channels:
{% if in0_d1 > 32 %}
{% if in0_d1 > 128 and in0_d1 % 128 %}
    SET LR1 {{cr.cend}} ; BLT.S LR15 {{cr.blocks}} channel_ready ;;
    SET LR1 CR0 ;;
    INC LR1 {{in0_d1 % 128}} ;;
    DEC LR1 2 ;;
channel_ready:
{% else %}
    SET LR1 {{cr.cend}} ;;
{% endif %}
{% endif %}
    SET LR3 LR4 ; SET LR5 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR5 1 ;;
{% if in0_d1 <= 32 %}
{% for c in range(in0_d1) %}
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 {% if not loop.last %}; ADD LR3 LR3 {{cr.stride}} ; LD.MULT R0 LR3 {{cr.in0}}{% endif %} ;;
{% endfor %}
{% else %}
gather:
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; ADD LR3 LR3 {{cr.stride}} ; BLT.S LR5 LR1 gather ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% endif %}
    LD.MULT R0 LR0 {{cr.bias}} ;;
{% if in0_d1 > 128 and in0_d1 % 128 %}
    BLT.S LR15 {{cr.blocks}} full_store ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    B stored ;;
full_store:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
stored:
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR4 LR4 {{cr.block}} ; INC LR15 1 ; BLT.S LR15 {{cr.blocks}} channels ;;
    ADD LR14 LR14 {{cr.hchunks}} ; INC LR13 1 ; BLT.S LR13 {{cr.width}} width ;;
{% if in0_d1 > 32 %}
    SET LR1 CR0 ;;
    INC LR1 127 ;;
{% endif %}
    INC LR11 1 ; INC LR10 1 ; BLT.S LR11 LR1 samechunk ;;
    SET LR11 CR0 ; INC LR12 1 ;;
samechunk:
    BLT.S LR10 LR6 height ;;
    SET LR10 CR0 ; ADD LR8 LR8 {{cr.batchstride}} ; INC LR9 1 ; BLT.S LR9 LR7 batch ;;
    HALT ;;
