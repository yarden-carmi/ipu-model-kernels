    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR11 127 ; SET LR4 CR0 ;;
batch:
    SET LR3 LR10 ; SET LR8 CR0 ;;
{% macro gather_one() %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; INC LR9 1 ; ADD LR1 LR1 {{cr.step}} ;;
{% endmacro %}
width:
    SET LR1 LR3 ; SET LR5 LR4 ; SET LR6 CR0 ;;
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% if in0_d1 <= 32 %}
{% for i in range(in0_d1) %}
    {{ gather_one() }}
{% endfor %}
{% else %}
item:
    {{ gather_one() }}
    BLT.S LR9 LR11 not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
not_full:
    INC LR6 1 ; BLT.S LR6 {{cr.items}} item ;;
{% endif %}
{% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    ADD LR3 LR3 {{cr.rem}} ; INC LR8 1 ;;
    BLT.S LR8 {{cr.width}} width ;;
{% if in0_d0 > 128 %}
    INC LR4 1 ; BLT.S LR4 LR11 batch_lane_ok ;;
    SET LR4 CR0 ; INC LR10 1 ;;
batch_lane_ok:
{% else %}
    INC LR4 1 ;;
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{cr.batches}} batch ;;
    HALT ;;
