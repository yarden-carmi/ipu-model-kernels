{# Transpose packed feature slots into token lanes; the two layouts are fixed by neighbours. #}
{% if in0_d1 == 1 and 32 * in0_d0 <= 128 %}
{% macro slots(n) %}
{% for s in range(n) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR6 {{in0_d0}} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
one_batch:
    SET LR3 CR0 ; SET LR9 CR0 ;;
{% if in0_d2 // 32 %}
one_group:
    SET LR6 LR8 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    {{ slots(32) }}
    INC LR3 1 ; INC LR9 1 ; BLT.S LR9 {{cr.elements}} one_group ;;
{% endif %}
{% if in0_d2 % 32 %}
    SET LR6 LR8 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    {{ slots(in0_d2 % 32) }}
{% endif %}
    INC LR8 1 ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} one_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 126 ; SET LR13 CR0 ;;
    INC LR13 32 ;;
batch:
    SET LR6 LR8 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ;;
channel:
    SET LR3 LR4 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% if in0_d1 // 128 %}
pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.groupstride}} ; INC LR5 1 ; BLT.S LR5 LR14 pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ; INC LR11 1 ; BLT.S LR11 {{cr.rows}} pixel ;;
{% endif %}
{% if in0_d1 % 128 %}
    SET LR7 CR0 ;;
{% if in0_d1 % 128 > 1 %}    INC LR7 {{in0_d1 % 128 - 2}} ;;{% else %}    DEC LR7 1 ;;{% endif %}
tail_pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.groupstride}} ; INC LR5 1 ; BLT.S LR5 LR7 tail_pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR6 {{in0_d0}} ; INC LR9 1 ; INC LR12 1 ;;
    BLT.S LR12 LR13 lane_ok ;;
    SET LR6 LR8 ; SET LR12 CR0 ; ADD LR4 LR4 {{cr.padrows}} ;;
lane_ok:
    BLT.S LR9 {{cr.groups}} channel ;;
    INC LR8 1 ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
